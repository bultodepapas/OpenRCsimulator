## Checksummed Variant packets shared by the ORFL recorders.
extends RefCounted

const MAGIC := "ORFL0001"
const MAX_PACKET := 16 * 1024 * 1024
const HEADER_BYTES := 36 # Length followed by the SHA-256 digest.
const DISK_ERROR := "Flight log disk write failed; file is incomplete."


## The header packet flushes this prefix together with its own frame.
static func write_magic(file: FileAccess) -> bool:
	return file.store_buffer(MAGIC.to_ascii_buffer()) and file.get_position() == MAGIC.length()


static func append_packet(file: FileAccess, value: Dictionary, prior_chain: PackedByteArray, max_bytes: int) -> Dictionary:
	return append_payload(file, var_to_bytes(value), prior_chain, max_bytes)


## Full streamed blocks supply their existing SHA-256. Other callers hash the encoded payload here.
static func append_payload(file: FileAccess, payload: PackedByteArray, prior_chain: PackedByteArray,
		max_bytes: int, digest := PackedByteArray()) -> Dictionary:
	if payload.is_empty() or payload.size() > MAX_PACKET:
		return {ok = false, error = "Flight log packet exceeds bounded format.", code = ERR_INVALID_DATA}
	var expected_end := file.get_position() + HEADER_BYTES + payload.size()
	if expected_end > max_bytes:
		return {ok = false, error = "Flight log byte limit exceeded; file is incomplete.", code = ERR_FILE_CANT_WRITE}
	if digest.is_empty():
		digest = sha256(payload)
	elif digest.size() != 32:
		return {ok = false, error = "Invalid flight log packet digest.", code = ERR_INVALID_DATA}
	var stored_length := file.store_32(payload.size())
	var stored_digest := file.store_buffer(digest)
	var stored_payload := file.store_buffer(payload)
	file.flush()
	# A buffered short write can leave get_error() at OK after the flush.
	if not stored_length or not stored_digest or not stored_payload or file.get_error() != OK or file.get_position() != expected_end:
		return {ok = false, error = DISK_ERROR, code = ERR_FILE_CANT_WRITE}
	return {ok = true, chain = sha256(prior_chain + digest)}


static func sha256(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


## No object decoding. Bounds and checksum are checked before decoding a packet.
static func read_packet(file: FileAccess) -> Dictionary:
	var remaining := file.get_length() - file.get_position()
	if remaining < HEADER_BYTES:
		return {ok = false, error = "Missing footer or truncated packet header."}
	var size := file.get_32()
	if size <= 0 or size > MAX_PACKET or size > remaining - HEADER_BYTES:
		return {ok = false, error = "Invalid or truncated packet length."}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(size)
	if sha256(bytes) != digest:
		return {ok = false, error = "Packet checksum mismatch."}
	var value: Variant = bytes_to_var(bytes)
	if not value is Dictionary:
		return {ok = false, error = "Packet is not a dictionary."}
	return {ok = true, value = value, digest = digest}
