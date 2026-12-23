# Atlas recovery inputs

These files were captured/recovered for analysis. They are not a verified working loader.

## Files

- `atlas-obfuscated-original.lua.txt` — original Luraph-protected Atlas source.
  - Size: 2,414,879 bytes
  - SHA-256: `c865878122e254255c387832b6fd4538830583ea8aca10bb6b9a722e47b1687b`
- `atlas-recovered-vm.lua` — source passed to the intercepted `loadstring` after Luraph decompression. It is still a VM/interpreter payload, not devirtualised ordinary Atlas code.
  - Size: 232,792 bytes
  - SHA-256: `1a013cb2f740d0fa545a7699b1f88f36535e8e937329b00f9713f20aa358fcc1`
- `atlas-vm-buffer.bin.b64` — captured binary buffer encoded as Base64 because this repository upload uses text files.
  - Decoded size: 1,859,437 bytes
  - SHA-256 of decoded binary: `d0d5ef978112ed5a1cf9c8fe397e29076b86e6c5503d682184eab39ef32a9a28`

## Buffer decoding

Decode `atlas-vm-buffer.bin.b64` as Base64 to obtain the exact `atlas-vm-buffer.bin` bytes before using it. Do not pass the Base64 text directly as the VM buffer.

## Important

The recovered Lua source and binary buffer were captured from the same intercepted Luraph decompression call. The capture harness stopped before executing the recovered Atlas payload. The recovered source expects the matching buffer as its argument. No successful Roblox/Delta execution test has been performed.
