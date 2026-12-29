//! Under the client: one request to the service and its answer. [`HttpWire`] sends it over
//! HTTPS through `hyperbox-net` (rustls, same-origin redirects only, timeouts); the in-memory
//! [`crate::demo::DemoService`] answers it in the demo, the captures and the app's tests.

use std::sync::Arc;

use hyperbox_core::contract::BoxFuture;
use hyperbox_net::http::retry_after;
use hyperbox_net::{Budget, Http, Lane, Limiter, Transport};
use reqwest::header::{CONTENT_TYPE, HeaderMap};
use reqwest::{Method, StatusCode};
use url::Url;

use crate::error::{Failure, Result};

/// The test override `HYPERBOX_BOOKING_URL`, trimmed, or empty. The app's own server comes from
/// its settings; there is no fixed server name.
pub fn base_url() -> String {
    std::env::var("HYPERBOX_BOOKING_URL")
        .ok()
        .map(|v| v.trim().trim_end_matches('/').to_owned())
        .unwrap_or_default()
}

/// The host and path that booking links start with, without the scheme
/// (`book.example.com`).
pub fn link_base(url: &str) -> String {
    url.trim_end_matches('/')
        .trim_start_matches("https://")
        .trim_start_matches("http://")
        .to_owned()
}

/// One call. `path` starts with `/api/`; its id segments are already encoded.
#[derive(Clone, PartialEq, Eq)]
pub struct Request {
    pub method: Method,
    pub path: String,
    pub query: Vec<(String, String)>,
    /// JSON.
    pub body: Option<Vec<u8>>,
    /// The API key (`Authorization: Bearer`); `None` for the calls without auth.
    pub key: Option<Arc<str>>,
    /// The server's sign-up key (`X-Signup-Key`); only `POST /api/v1/hosts` and
    /// `POST /api/v1/recover` carry it.
    pub signup_key: Option<Arc<str>>,
}

impl std::fmt::Debug for Request {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("Request")
            .field("method", &self.method)
            .field("path", &self.path)
            .finish_non_exhaustive()
    }
}

/// A whole answer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reply {
    pub status: StatusCode,
    pub body: Vec<u8>,
    /// Seconds from `Retry-After`.
    pub retry_after: Option<u64>,
}

impl Reply {
    pub fn json(status: StatusCode, value: &serde_json::Value) -> Self {
        Self {
            status,
            body: value.to_string().into_bytes(),
            retry_after: None,
        }
    }
}

pub trait Wire: Send + Sync {
    fn send(&self, request: Request) -> BoxFuture<'_, Result<Reply>>;
}

/// The service over HTTPS.
pub struct HttpWire {
    base: String,
    http: Http,
}

/// The service is one host for the whole app, and the app sends a few calls a minute.
const BUDGET: Budget = Budget {
    rate: 10.0,
    min_rate: 1.0,
    burst: 20.0,
};
/// A CSV export of every booking can be large; nothing else comes near.
const MAX_ANSWER: usize = 32 << 20;

impl HttpWire {
    /// `base`: `https://book.<domain>` or `http://localhost` for a local server.
    pub fn new(base: &str) -> Result<Self> {
        let url = Url::parse(base).map_err(|_| invalid_address())?;
        let local = matches!(
            url.host_str(),
            Some("localhost" | "127.0.0.1" | "::1" | "[::1]")
        );
        match url.scheme() {
            "https" => Self::build(base, true),
            "http" if local => Self::build(base, false),
            _ => Err(invalid_address()),
        }
    }

    /// A local test server without TLS: only for tests.
    pub fn insecure_for_tests(base: &str) -> Result<Self> {
        Self::build(base, false)
    }

    fn build(base: &str, https_only: bool) -> Result<Self> {
        let invalid = invalid_address;
        Url::parse(base).map_err(|_| invalid())?;
        let mut builder = Http::builder().https_only(https_only);
        if !https_only {
            builder = builder.without_timeouts();
        }
        let http = builder
            .build(Arc::new(Limiter::new(BUDGET)), busy)
            .map_err(|_| invalid())?;
        Ok(Self {
            base: base.trim_end_matches('/').to_owned(),
            http,
        })
    }

    async fn call(&self, request: Request) -> Result<Reply> {
        let mut url = Url::parse(&format!("{}{}", self.base, request.path))
            .map_err(|_| Failure::unreachable())?;
        if !request.query.is_empty() {
            url.query_pairs_mut().extend_pairs(&request.query);
        }
        self.http.limiter().take(1, Lane::Now).await;
        let mut builder = self.http.request(request.method, url);
        if let Some(key) = &request.key {
            builder = builder.bearer_auth(key);
        }
        if let Some(key) = &request.signup_key {
            builder = builder.header("x-signup-key", key.as_ref());
        }
        if let Some(body) = request.body {
            builder = builder.header(CONTENT_TYPE, "application/json").body(body);
        }
        let answer = self
            .http
            .send_limited(builder, None, MAX_ANSWER)
            .await
            .map_err(|e| match e {
                Transport::Invalid(_) => Failure::new(hyperbox_core::contract::Error::Rejected(
                    "Hyperbox could not make this booking request.".into(),
                )),
                Transport::Offline(_) | Transport::Cut { .. } => Failure::unreachable(),
            })?;
        if answer.too_large || answer.cut {
            return Err(Failure::unreachable());
        }
        Ok(Reply {
            status: answer.status,
            retry_after: answer.busy.or_else(|| retry_after(&answer.headers)),
            body: answer.body,
        })
    }
}

fn invalid_address() -> Failure {
    Failure::new(hyperbox_core::contract::Error::Invalid(
        "The booking service address is not valid.".into(),
    ))
}

/// A 429 or a 503 holds the next calls for the time the service names.
fn busy(status: StatusCode, headers: &HeaderMap, _: &[u8]) -> Option<u64> {
    (status == StatusCode::TOO_MANY_REQUESTS || status == StatusCode::SERVICE_UNAVAILABLE)
        .then(|| retry_after(headers).unwrap_or(30))
}

impl Wire for HttpWire {
    fn send(&self, request: Request) -> BoxFuture<'_, Result<Reply>> {
        Box::pin(self.call(request))
    }
}

/// One path segment: ids are URL-safe, but nothing the service sends can change the path.
pub(crate) fn segment(id: &str) -> String {
    let mut out = String::with_capacity(id.len());
    for byte in id.bytes() {
        if byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'_' | b'.' | b'~') {
            out.push(byte as char);
        } else {
            out.push_str(&format!("%{byte:02X}"));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_segment_cannot_leave_its_place_in_the_path() {
        assert_eq!(segment("et_1-a.b~"), "et_1-a.b~");
        assert_eq!(segment("../host"), "..%2Fhost");
        assert_eq!(segment("a?b#c d"), "a%3Fb%23c%20d");
    }

    #[test]
    fn plain_http_is_refused_outside_tests_and_allowed_for_localhost() {
        let failure = HttpWire::new("http://book.example.com").err().unwrap();
        assert!(!failure.text().contains("example.com"));
        assert!(!failure.retries());
        assert!(HttpWire::new("http://localhost:8787").is_ok());
        assert!(HttpWire::new("http://127.0.0.1:8787").is_ok());
    }
}
