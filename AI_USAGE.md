# AI Usage Disclosure

This repository uses AI coding assistants as engineering productivity tools in accordance with the 2026 MoonBit Hackathon rules.

## Scope of AI Assistance

- Architecture exploration, `mooncakes.io` ecosystem gap surveying, and interface contract drafting;
- Generating MoonBit implementation modules, unit tests, independent Python verification scripts, and documentation drafts;
- Diagnosing compiler diagnostics, numerical edge cases, and cross-backend build/test failures.

## Human Ownership & Verification Practices

- All algorithmic choices, scope boundaries, and engineering trade-offs are reviewed and verified against mathematical ground truth and independent Python reference checks;
- Every public API and CLI workflow is validated via deterministic unit tests, independent reference checks (dense geometric sampling, third-party PNG decoding, TrueType contour cross-checking), negative/failure-injection tests, and automated multi-target CI (`wasm`, `wasm-gc`, `js`, `native` across Ubuntu, macOS, and Windows);
- Project submission proposals and milestone decisions are authored and owned by the participant (`dingyu824`).
