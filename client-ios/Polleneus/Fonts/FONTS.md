# Bundled fonts — provenance (ID4 / identity-hygiene reviewed exemption)

Unmodified official foundry releases, SIL OFL 1.1 (license texts alongside, also bundled in-app).
Static instances by design: kickoff ID4 prefers statics over variable-font axis plumbing, and
shipping foundry-built statics avoids creating OFL "Modified Versions" ourselves.
The hygiene gate exempts `Polleneus/Fonts/*.ttf` from its encoding sweep on the strength of this
record: verify a re-downloaded file's SHA-256 against this table before ever replacing one.

| File | Version / source | SHA-256 |
|---|---|---|
| MartianMono-StdLt.ttf | v1.1.0 — github.com/evilmartians/mono releases, martian-mono-1.1.0-ttf.zip | `34f71b5a4961d20018943e43d5f4bbafacbf7ae429ae2ea4734b22c2e7e4e9bb` |
| MartianMono-StdRg.ttf | v1.1.0 — same zip | `7ccf33cd01e123d9bf0e0da695440351550c70e572951455a84d22cf55e1d9b4` |
| MartianMono-StdMd.ttf | v1.1.0 — same zip | `d4f2b5f9c2a389d1e559ab90fc3b2a121aa3e43838e8129fed229f5c07dc6236` |
| MartianMono-StdBd.ttf | v1.1.0 — same zip | `a18cae80b9f4659c8d75e5568e3f0fec7dcca7a3877eba3e87d290701beeb7b1` |
| Archivo-Regular.ttf | Omnibus-Type/Archivo @ b5d63988ce19d044d3e10362de730af00526b672, fonts/ttf/ | `59fbfd8a9bb41301bfe950e7b097fd42d52af224a07761e2c1b2c959a4c9cf9a` |
| Archivo-Medium.ttf | same ref | `6d42123d7954e72600b2e29284a9c8c95cddb4372b21cd3d2a5e8cd4f231f36b` |
| Archivo-SemiBold.ttf | same ref | `6598b6ed816158767a7633bdfb01d78daf54cab4cd4d9d3cc0cfd995f4723083` |
| Archivo-Bold.ttf | same ref | `951a0ebab63b1bb0d90a26c27625bda803d570dace3851fa2f1eea65852d8983` |

PostScript names equal the file basenames (probed at acquisition); `Theme/Type.swift` references
them and `FontTests` fails if any face stops resolving.
