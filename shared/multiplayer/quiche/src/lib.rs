//! MP-PUB-00b. Keep certificate trust local to the QUIC adapter.
use boring::ssl::{SslContextBuilder, SslMethod};
use quiche::Config;

/// Return a quiche configuration with an empty trust store. The C++ adapter
/// loads the room CA explicitly and requires peer verification. The default
/// constructor also consults OS roots or process-wide certificate settings.
/// Ownership follows quiche_config_new and ends at quiche_config_free.
#[no_mangle]
pub extern "C" fn openrc_quiche_config_new(version: u32) -> *mut Config {
    let Ok(context) = SslContextBuilder::new(SslMethod::tls()) else {
        return std::ptr::null_mut();
    };
    match Config::with_boring_ssl_ctx_builder(version, context) {
        Ok(config) => Box::into_raw(Box::new(config)),
        Err(_) => std::ptr::null_mut(),
    }
}
