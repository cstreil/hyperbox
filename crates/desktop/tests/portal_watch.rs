//! The app reads the portal again in the callback of a change: the watch must live through it and
//! tell the next change too. A fake portal on a private bus. Its own test binary: the portal finds
//! its bus through the environment.
#![cfg(target_os = "linux")]

mod common;

use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Arc, mpsc};
use std::time::Duration;

use common::Bus;
use hyperbox_desktop::linux::portal;
use zbus::object_server::SignalEmitter;
use zbus::zvariant::{OwnedValue, Value};

const PATH: &str = "/org/freedesktop/portal/desktop";
const APPEARANCE: &str = "org.freedesktop.appearance";

struct Portal(Arc<AtomicU32>);

#[zbus::interface(name = "org.freedesktop.portal.Settings")]
impl Portal {
    fn read_one(&self, _namespace: &str, key: &str) -> zbus::fdo::Result<OwnedValue> {
        match key {
            "color-scheme" => Ok(OwnedValue::from(self.0.load(Ordering::SeqCst))),
            _ => Err(zbus::fdo::Error::Failed("not found".into())),
        }
    }
    #[zbus(signal)]
    async fn setting_changed(
        emitter: &SignalEmitter<'_>,
        namespace: &str,
        key: &str,
        value: Value<'_>,
    ) -> zbus::Result<()>;
}

#[test]
fn each_change_is_read_in_the_callback() {
    let bus = Bus::start();
    // SAFETY: set before the runtime starts any thread; this binary has no other test.
    unsafe { std::env::set_var("DBUS_SESSION_BUS_ADDRESS", &bus.address) };
    let runtime = tokio::runtime::Runtime::new().unwrap();
    let scheme = Arc::new(AtomicU32::new(0));
    let desktop = runtime
        .block_on(async {
            zbus::connection::Builder::address(bus.address.as_str())?
                .serve_at(PATH, Portal(scheme.clone()))?
                .name("org.freedesktop.portal.Desktop")?
                .build()
                .await
        })
        .unwrap();
    let (seen_tx, seen) = mpsc::channel();
    std::thread::spawn(move || {
        portal::watch(move || {
            let read = portal::read().expect("the portal answers");
            seen_tx.send(read.color_scheme).is_ok()
        })
    });
    let change = |to: u32| {
        scheme.store(to, Ordering::SeqCst);
        runtime
            .block_on(async {
                let emitter = SignalEmitter::new(&desktop, PATH)?;
                Portal::setting_changed(&emitter, APPEARANCE, "color-scheme", to.into()).await
            })
            .unwrap();
    };
    // The watch starts on its own thread: send the first change until it hears one.
    let first = (0..50).find_map(|_| {
        change(1);
        seen.recv_timeout(Duration::from_millis(100)).ok()
    });
    assert_eq!(first, Some(Some(1)), "the first change");
    change(2);
    let second = std::iter::from_fn(|| seen.recv_timeout(Duration::from_secs(5)).ok())
        .find(|s| *s == Some(2));
    assert_eq!(second, Some(Some(2)), "the next change");
}
