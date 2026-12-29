//! `ImageServer`, the QML singleton for the person's own signature image server: its address
//! (settings file) and upload key (keyring), and whether logo and link icon uploads work.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// The image server address (`https://img.example.com`); empty when none is set.
        #[qproperty(QString, server, READ, NOTIFY)]
        /// An upload key is saved for this address.
        #[qproperty(bool, key_set, READ, NOTIFY, cxx_name = "keySet")]
        /// Address and key are set, so uploads can work.
        #[qproperty(bool, ready, READ, NOTIFY)]
        type ImageServer = super::ImageServerRust;

        /// Saves the address and upload key; an empty key keeps the saved one for the same
        /// address. Emits `saved` with the error text, or empty on success.
        #[qinvokable]
        fn save(self: Pin<&mut ImageServer>, server: &QString, key: &QString);
        /// Reads the settings and keyring again.
        #[qinvokable]
        fn refresh(self: Pin<&mut ImageServer>);
        #[qsignal]
        fn saved(self: Pin<&mut ImageServer>, error: QString);
    }
    impl cxx_qt::Initialize for ImageServer {}
    impl cxx_qt::Threading for ImageServer {}
}

use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::service::service;

#[derive(Default)]
pub struct ImageServerRust {
    server: QString,
    key_set: bool,
    ready: bool,
}

impl cxx_qt::Initialize for qobject::ImageServer {
    fn initialize(self: Pin<&mut Self>) {
        self.refresh();
    }
}

impl qobject::ImageServer {
    fn load(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        service().spawn(async move {
            let (server, key_set) = service().image_server_settings().await;
            let _ = qt.queue(move |mut s| {
                s.as_mut().apply(server, key_set);
            });
        });
    }

    fn apply(mut self: Pin<&mut Self>, server: String, key_set: bool) {
        let ready = !server.is_empty() && key_set;
        let (changed_server, changed_key, changed_ready) = {
            let mut rust = self.as_mut().rust_mut();
            let changed_server = rust.server.to_string() != server;
            let changed_key = rust.key_set != key_set;
            let changed_ready = rust.ready != ready;
            rust.server = QString::from(server.as_str());
            rust.key_set = key_set;
            rust.ready = ready;
            (changed_server, changed_key, changed_ready)
        };
        if changed_server {
            self.as_mut().server_changed();
        }
        if changed_key {
            self.as_mut().key_set_changed();
        }
        if changed_ready {
            self.as_mut().ready_changed();
        }
    }

    fn save(self: Pin<&mut Self>, server: &QString, key: &QString) {
        let (server, key) = (server.to_string(), key.to_string());
        let qt = self.qt_thread();
        service().spawn(async move {
            let result = service().save_image_server(&server, &key).await;
            let error = match result {
                Ok(()) => String::new(),
                Err(text) => crate::external_texts::text(text),
            };
            let (server, key_set) = service().image_server_settings().await;
            let _ = qt.queue(move |mut s| {
                s.as_mut().apply(server, key_set);
                s.saved(QString::from(error.as_str()));
            });
        });
    }

    fn refresh(self: Pin<&mut Self>) {
        self.load();
    }
}
