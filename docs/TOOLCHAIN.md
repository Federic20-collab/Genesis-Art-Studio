<!-- SPDX-License-Identifier: CC0-1.0 -->
# Windows development environment

Local inventory recorded on 14 December 2026. Target and test host are Windows 10 Home x64, build 19045.

| Component | Observed version | Local use |
| --- | --- | --- |
| DMD | 2.112.0 | Compile D source for x64 |
| DUB | 1.41.0 | Available, no packages required |
| rdmd | 20260106 | Available |
| LLD | 9.0.0 | Bundled with DMD, unused |
| Visual Studio 2022 Build Tools | 17.14.37301.10 | Locate x64 tools with vswhere |
| MSVC | 14.44.35207 | Link and inspect the executable |
| Windows SDK | 10.0.26100.0 | Windows x64 import libraries |
| Node.js | 24.15.0 | Optional local MCP client bridge and tests using built-in modules |
| PowerShell | 5.1.19041.6456 and 7.7.0 | Verification script tested with both hosts |
| Git for Windows | 2.53.0.windows.2 | Version control |

The active compiler is `C:\D\dmd2\windows\bin64\dmd.exe`. The same installation has a second set of tools under `windows\bin`. Neither LDC nor GDC was found on the active PATH. The SDK also contains DirectWrite and Windows Imaging Component headers and import libraries. The app uses DirectWrite for interface text. Phase 004 uses Windows Imaging Component for transparent PNG encoding.

## Build and verification

Run [check.ps1](../check.ps1) with 64-bit PowerShell. DMD must be on PATH. The script locates Visual Studio Build Tools and the Windows SDK on the machine. A Visual Studio command prompt and a network connection are unnecessary.

All targets use DMD's [BetterC mode](https://dlang.org/spec/betterc.html) and an explicit x64 entry point. The linker disables default libraries and links the explicit Windows import libraries for each target. This keeps the test small and makes the direct dependencies easy to inspect. The full editor's runtime choice remains open.

The installed D headers provide the Win32 declarations and IUnknown. No Direct2D factory binding was found there. The [Direct2D binding](../source/studio/platform/direct2d.d) uses the factory interface identifier from the local SDK and the documented [D2D1CreateFactory API](https://learn.microsoft.com/en-us/windows/win32/api/d2d1/nf-d2d1-d2d1createfactory).

| Test | Passing result |
| --- | --- |
| DMD dependency report | Imported files resolve inside the compiler's runtime headers or the target's listed sources |
| Windows probe direct imports | KERNEL32.dll, USER32.dll and d2d1.dll |
| Win32 | GetDesktopWindow returns a valid handle |
| Direct2D | Create a single-threaded factory and release it |
| Process | Exit code 0. Codes 10 and 20 identify desktop and factory failures respectively. |

The Phase 000 probe still runs. Phase 001 adds a navigation test executable using KERNEL32.dll and a GUI executable using KERNEL32.dll, USER32.dll, d2d1.dll, DWrite.dll and dwmapi.dll. The latter two support interface text and the optional dark window frame. The Windows host uses the native Segoe UI font. No font files are copied.

Each target produces `build/<target>.imports.txt` and `build/<target>.dependencies.txt`. Target names are `windows_probe`, `view_tests`, `curve_tests`, `shape_tests`, `stop_tests`, `gradient_tests`, `opacity_tests`, `group_tests`, `selection_tests`, `history_tests`, `node_tests`, `transform_tests`, `document_tests`, `eye_tests`, `object_tests`, `live_tests`, `recovery_tests`, optional `bridge_fixture` and `studio`. The app uses BetterC, explicit entry points and the x64 floating-point marker in `startup.d`. The build requests reproducible linking and compares executable hashes before replacing a previous copy. Generated files and reports stay local.

The build script verifies each executable's imports before running it. Seventeen required programs cover the Windows probe, navigation, curve editing, closed shapes, gradient stops, editable gradients, paint opacity, named groups, multi-selection, revision history, edge and anchor edits, transforms, document IO, artwork, object management, live sessions and recovery. Both the curve and shape tests use only KERNEL32.dll. DMD supplies a square root intrinsic from core.math. The Phase 003 GUI also imports COMDLG32.dll for the Windows color picker, bringing the app to six direct DLL imports. Phase 004 adds ole32.dll for COM and memory streams. That version of the GUI had seven direct imports. The document tests use KERNEL32.dll, d2d1.dll and ole32.dll.

The script runs the document tests in a unique directory under `build`. It reads exported SVG with the .NET XML parser and decodes exported PNG using System.Drawing. This checks transparency, antialiasing, dimensions and the expected colors of overlapping objects. The script cleans up its own test files. The tests require the local Windows PNG codec. The GUI is checked manually. See [Phase 001](PHASE-001.md), [Phase 002](PHASE-002.md), [Phase 003](PHASE-003.md) and [Phase 004](PHASE-004.md) for the observed results.

Phase 005 adds ADVAPI32.dll to the app for the pipe security descriptor, bringing the total to eight direct imports. The native eye test uses KERNEL32.dll, d2d1.dll and ole32.dll. The live protocol test uses only KERNEL32.dll. It runs synthetic requests in a temporary directory. The script runs both tests without connecting to any open user session. The [live client](../live.ps1) uses the .NET named pipe classes supplied with PowerShell. No additional runtime is distributed. See [Phase 005](PHASE-005.md).

[Phase 006](PHASE-006.md) adds an object test that uses only KERNEL32.dll. The Studio app now also imports GDI32.dll for the native search and rename fields, for a total of nine direct imports.

[Phase 007](PHASE-007.md) adds `recovery_tests`, using only KERNEL32.dll. It exercises local recovery using synthetic files inside its own build fixture. Successful runs leave that folder empty. The app keeps the same nine direct imports.

[Phase 008](PHASE-008.md) extends the object, document, Live and recovery tests. An opaque hidden rectangle covers the export fixture. The SVG path list and decoded PNG pixels must still match the three visible objects. A filled locked shape must remain visible. No new runtime or DLL is needed.

[Phase 009](PHASE-009.md) adds an optional Node.js test. When Node.js 24.15 or newer is available, `check.ps1` builds the D bridge fixture with KERNEL32.dll, runs the MCP tests and checks saved drawings after each request. The test communicates with its own standard-stream child process and leaves any live user session alone. It never uses a model, API key, package manager or external service. Node.js stays outside the repository under its own terms.

[Phase 010](PHASE-010.md) extends the bridge fixture to use the real renderer. Its direct dependencies are now KERNEL32.dll, d2d1.dll and ole32.dll, the same as the document test. The tests check scaled and cropped PNG pixels, ordered transfer and the MCP image result. The application adds no new imports.

[Phase 011](PHASE-011.md) adds `transform_tests` with KERNEL32.dll as its only direct dependency. The D compiler provides the sine and cosine intrinsics used for rotation.

[Phase 012](PHASE-012.md) adds `node_tests` using KERNEL32.dll. To verify source changes while Studio is open, run `.\check.ps1 -Candidate`. It runs the same checks and writes `build/Genesis Art Studio Candidate.exe` and `build/CANDIDATE.json`. The main executable and its build record stay untouched. Close the main application after saving your work and run `.\check.ps1` to install the verified build in its usual place. Avoid overlapping builds because intermediate files are shared.

[Phase 013](PHASE-013.md) adds `history_tests` with KERNEL32.dll as its only direct dependency. The tests exercise history retention, multiple wraps, branching and set transforms. No runtime library is added.

[Phase 014](PHASE-014.md) adds `selection_tests` using KERNEL32.dll. Multi-object selection, framing, history, gesture cancellation, duplication, deletion and order use the platform-independent editor. The optional MCP test verifies the exact set of five read-only tools.

[Phase 015](PHASE-015.md) adds `group_tests` with KERNEL32.dll as its only direct dependency. The document tests now check drawing formats 1–3 and escaped SVG group attributes. The eye test renders Lagoon before and after grouping and compares PNG bytes in memory.

## External components

The installed DMD license file and the imported Win32 declaration headers identify the [Boost Software License 1.0](https://www.boost.org/LICENSE_1_0.txt). Microsoft tools, SDK components and Windows libraries remain external under their own terms. No compiler, SDK, third-party source package, runtime or DLL is included in the repository.

Before distributing any future binary, review its linked libraries, bundled files, origins and required notices. The current checks cover the D import paths and each target's direct DLL list. They do not audit transitive system DLLs, dynamically loaded code or future release packages.

[Phase 016](PHASE-016.md) adds `opacity_tests` using KERNEL32.dll. The document tests cover formats 1–4, SVG paint attributes and the PNG colors and alpha of overlapping fills, a shape outline and an open stroke. The optional bridge test exercises 21 tools.

[Phase 017](PHASE-017.md) adds `gradient_tests` using KERNEL32.dll. The existing Direct2D interface now includes gradient stops and brushes. The app has the same nine direct Windows imports. File tests cover formats 1–5, linear and radial PNG pixels, a magnified crop and SVG gradient references. The optional bridge test now covers 22 tools.

[Phase 018](PHASE-018.md) adds `stop_tests` using KERNEL32.dll. Document and export checks cover formats 1–6, a full 512-shape drawing with eight stops per gradient, SVG opacity and raster samples including overlapping alpha settings. The optional bridge test exercises 23 tools. The application adds no Windows imports.

[Phase 019](PHASE-019.md) adds `preset_tests` using KERNEL32.dll. The test opens two independent readers on an isolated palette in the build directory, checks stale writes and reopens the saved presets. The optional bridge test exercises 25 tools, including palette inspection and application. The editor keeps the same nine direct Windows imports.
