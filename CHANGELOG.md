# Changelog

All notable changes to Nova Assistant are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Android 16 KB compatibility: exclude unused QNN NPU libraries and
  MediaPipe `libimagegenerator_gpu.so`, force AndroidX DataStore 1.2.1
  (RELRO-clean `libdatastore_shared_counter.so`), and extend
  `scripts/check-16kb.ps1` to enforce the GNU_RELRO end rule that Android
  17 uses for the debug compatibility dialog.

## [0.4.10] - 2026-12-31

### Added

- MIT `LICENSE` and F-Droid FOSS hygiene: PDF text extraction via
  `flutter_pdf_text` (MIT) instead of Syncfusion, Fastlane listing draft,
  release signing from `ANDROID_KEYSTORE_*` env (no embedded debug keystore),
  and a draft `fdroid/dev.nova.assistant.yml` recipe.
- Fastlane / F-Droid listing copy (en-US and de-DE) and four phone screenshots.
- Android product flavors `play` (default) and `foss`. The FOSS build omits
  MediaPipe inference, rejects imported `.task` models, and excludes Google
  Play / GMS / Firebase / Data Transport from the runtime classpath.
- Copy button on fenced code blocks in chat bubbles.
- Release R8 keep rule for PdfBox `JP2Decoder` after JP2ForAndroid was
  removed for 16 KB alignment.

### Changed

- Strip leftover session `7abc09` `AGENT_DBG` ingest instrumentation from Dart
  and the Android prefs scrub (scrub behavior unchanged).
- Diffusion / Z-Image download progress now persists on the existing 200ms
  throttle instead of rewriting the download list on every socket chunk.
- Adult Mode is off until the user opts in.
- Privacy copy is local-first: optional cloud chat, remote LAN inference,
  Hugging Face downloads, MCP, and some tools can send data off the device
  when enabled or used.
- Cleartext HTTP is disabled except for localhost / emulator loopback.
- CI, CodeQL, and GitHub Release APK builds use `--flavor play`.
- `scripts/release.ps1` builds `--flavor play` by default (`-Flavor foss`
  for the F-Droid APK) and looks for the flavored artifact names.
- Material widgets now import `package:material_ui/material_ui.dart`
  instead of the deprecated `package:flutter/material.dart`.
- Android PDF text extraction no longer ships JP2ForAndroid /
  `libopenjpeg.so` (4 KB ELF-aligned; JPEG2000 images in PDFs are not
  decoded). Home-screen widgets talk to native code over
  `dev.nova.assistant/widgets` instead of the `home_widget` plugin.
- `scripts/release.ps1` runs `scripts/check-16kb.ps1` after the release
  APK build (`-Skip16KbCheck` to bypass).
- `scripts/check-16kb.ps1` finds Linux and macOS NDK `llvm-readelf` and
  `zipalign` as well as the Windows `.exe` tools.

## [0.4.9] - 2026-10-14

### Changed

- On-device Z-Image Turbo produces coherent images (RoPE host loop + pad tokens)
### Added

- Z-Image graph integrity gate: the 14 published `.tflite` graphs are now
  verified by size + SHA-256 against the HuggingFace LFS oids before the
  3.5 GB encoder is mmap'd. Shapes alone could not catch a corrupt graph,
  and a bad encoder wastes a multi-minute run producing static. Verified
  files are remembered in a `.zimage_integrity.json` marker (size + mtime)
  so ~10 GB is not re-hashed every generation; mismatches fail closed with
  a delete-and-reinstall message.
- Z-Image text diagnostics now log `paddedIn` plus per-region `capFeatsPad`
  (zero-padded rows) and `capFeatsReal` (real token rows) stats, so the next
  conditioning-scale anomaly shows exactly which region diverges.
- Z-Image Turbo on-device image generation: complete native host loop
  (Qwen3 BPE tokenizer, `embed_tokens` lookup, `t_embedder` timestep MLP,
  patchify/unpatchify, CFG + Euler denoising, VAE decode). Covers the
  previously unrunnable 14-graph LiteRT set end to end at 256 px.
- Z-Image text encoder is now fed chat-templated prompts. `pipeline_z_image.py`
  applies the Qwen3 chat template before tokenising
  (`<|im_start|>user\n…<|im_end|>\n<|im_start|>assistant\n`), but the host
  loop passed the bare string. The encoder saw out-of-distribution text, the
  conditioning was near-noise, and generation produced random colours rather
  than a recognisable image. `QwenBpeTokenizer.encodeChatPrompt` splices the
  special tokens as ids, because the GPT-2 pre-tokenizer would otherwise
  shred `<|im_start|>` into separate pieces.
- Image-gen prompts no longer keep the punctuation users type between the ask
  and the subject: "generate an image of: a cat" produced the literal prompt
  `": a cat"`, and a leading `:` degrades the diffusion prompt.
- Image-gen asks behind a greeting ("hey, generate an image of a fox") are
  recognised instead of falling through to the LLM, which had no reliable way
  to emit the tool call and simply echoed the message. Greeting stripping runs
  before the "about existing images" guard, so non-image asks are unaffected.
- Beginner chat mode no longer drops generated images: its streaming
  `copyWith` omitted `imageData`, so a successful generation rendered as
  "Generated an image for …" with no image attached.
- Direct TFLite ByteBuffers are pooled per tensor slot and released with their
  interpreter. Allocating ~22 MB of fresh direct buffers per graph call left
  hundreds of MB unreclaimed (direct memory is only freed on GC), which is
  what pushed PSS past MIUI's hard 6 GB third-party cap and got the process
  killed mid-generation.
- Ranged-HTTP safetensors extraction (`readRemoteSafetensorsHeader`,
  `extractSafetensorsTensorsRemote`). Acquiring the Z-Image host tensors now
  transfers only the ~780 MB actually needed instead of staging both
  multi-GB base-checkpoint shards — a large cut in download time and phone
  storage. Falls back to locally staged shards when a server ignores
  `Range`.
- Z-Image pad-token assets (`cap_pad_token`, `x_pad_token`) are extracted
  with the other host tensors and loaded on Android via `PadTokensLoader`.

### Changed

- Migrate on-device inference from discontinued `flutter_gemma` packages to Flutter Edge AI 2.0 (`flutter_edge_ai`, `flutter_edge_ai_litertlm`, `flutter_edge_ai_mediapipe`, `flutter_edge_ai_speech`). Raise minimum Flutter SDK to 3.44.

### Fixed

- Z-Image Turbo on-device generation now produces a coherent image (verified
  end-to-end with prompt "a cute little cat" at 256 px / 8 steps /
  guidance 0). The LiteRT transformer graphs expect RoPE cos/sin in the
  `x` / `mask` slots as `[1,1,N,64]` — not ones/zeros — and the host loop
  now feeds those tensors (DIAG11). Earlier placeholders yielded pink,
  black, grey, or green static.
- Caption / image pad rows use the published `cap_pad_token` and
  `x_pad_token` tensors from the checkpoint (`PadTokensLoader`) instead of
  zeros, which had collapsed conditioning into colour mush.
- VAE decode remaps LiteRT output with `(x/2+0.5).clamp(0,1)` to match
  `pipeline_z_image.py`, fixing the all-black frame after a successful
  denoise.
- Host-side RMSNorm aligns caption features with the reference scale before
  the context embedder, replacing the grey-static regime from unnormalized
  encoder outputs.
- Android diffusion now depends on LiteRT (`com.google.ai.edge.litert`)
  instead of shipping both LiteRT and `tensorflow-lite`, which broke release
  builds with `checkReleaseDuplicateClasses`.
- Z-Image Turbo no longer produced colour mush instead of an image. The spec
  forced `guidance_scale = 1.0`, but Z-Image Turbo is guidance-distilled and
  `pipeline_z_image.py`'s own example runs `guidance_scale = 0.0` (where
  `do_classifier_free_guidance` is `guidance_scale > 0`). Running classifier-
  free guidance over a distilled checkpoint oversaturates the output. The
  spec now ships `steps = 8`, `guidance = 0.0` to match the reference, and
  `ZImagePipeline` skips the uncond branch entirely when guidance is zero.
- Safetensors extraction no longer buffers a whole tensor in the Dart heap
  before writing. `embed_tokens` is a 778 MB matrix; the `copy` callback now
  streams straight into the destination file.
- Z-Image Turbo no longer allocates an unused latent buffer or emits a
  misleading "Preparing latents" progress tick before dispatching to the
  host-loop path.
- Installed diffusion models that still need their host assets (tokenizer,
  `embed_tokens`, `t_embedder`, pad tokens) are no longer a dead end.
  Settings now shows an "assets needed for generation" state with a one-tap
  download, and the generation sheet offers the same action on that error.
  Previously the only route was uninstalling and re-downloading the
  multi-GB graphs.

## [0.4.8] - 2026-09-22

### Changed

- v0.4.8
## [0.4.7] - 2026-08-20

### Changed

- Activate keyword-triggered on-device image generation in chat flow
### Added

- Keyword-triggered image generation: ask "generate an image of a sunset over mountains" and Nova will use an on-device diffusion model (Z-Image-Turbo or FLUX.2-klein) to create and display the result inline in the chat. Image generation is now reachable from the Flutter chat layer — the tool wires through `_wantsGenerateImage`, `_toolsForQuery`, `generate_image` aliases, and the `imageData` rendering path.

### Fixed

- Image generation tool (`generate_image`) was implemented end-to-end on the native side but disconnected from the chat UI; it is now exposed to the model and its output is rendered in the chat bubble.






## [0.4.6] - 2026-08-11

### Changed

- v0.4.6
## [0.4.5] - 2026-07-28

### Changed

- v0.4.5
## [0.4.4] - 2026-07-27

### Changed

- v0.4.4
## [0.4.3] - 2026-07-24

### Changed

- v0.4.3
## [0.4.2] - 2026-07-19

### Changed

- v0.4.2
