"""TELEM-28. Country-only enrichment at the receiver. No remote lookups or per-address cache."""
import ipaddress
import logging

from .audience import COUNTRIES

log = logging.getLogger("openrc_telemetry")


def open_country_db(path):
    if path is None:
        return None
    try:
        import maxminddb

        reader = maxminddb.open_database(str(path))
        if reader.metadata().database_type in ("DBIP-Country-Lite", "GeoLite2-Country", "GeoIP2-Country"):
            return reader
        reader.close()
    except Exception:
        # Never surface database paths, data or exception strings to the service logs.
        pass
    log.warning("country category=database_unavailable")
    return None


def estimate_country(reader, address):
    if reader is None or not address or "%" in address:
        return "unknown"
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return "unknown"
    if ip.version == 6 and ip.ipv4_mapped:
        ip = ip.ipv4_mapped
    if not ip.is_global or ip.is_multicast or ip.is_reserved:
        return "unknown"
    try:
        record = reader.get(str(ip))
        # Network country only. Registration and represented countries describe different things.
        code = (record or {}).get("country", {}).get("iso_code")
        if isinstance(code, str) and code.isascii() and code.lower() in COUNTRIES:
            return code.lower()
    except Exception:
        # A bad database record must neither leak the address nor reject a valid batch.
        log.warning("country category=lookup_failed")
    return "unknown"
