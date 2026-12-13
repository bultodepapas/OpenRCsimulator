extends RefCounted

## Ambient instances are primary-view-only. The magnifier uses bit 18 and the
## lake probe uses bit 3. The planar camera copies the primary mask each frame.
const PRIMARY := 1 << 16
