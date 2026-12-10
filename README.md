# SimpleAppHub.TestApp

A small Avalonia desktop app for testing the SimpleAppHub install and launch flow.
The app opens a window titled `SimpleAppHub.TestApp` with the text “SimpleAppHub Test App”.

## Run from source

Install a .NET SDK that supports `net10.0`, then run:

```shell
dotnet run --project SimpleAppHub.TestApp
```

## Build release packages

From the repository root, run the following in Windows PowerShell 5.1 or PowerShell 7.
Packaging uses the .NET SDK and Python 3 (standard library only; `py -3` on Windows
or `python3` on other platforms). NuGet must be reachable on the first build unless
the Avalonia packages and runtime packs for all four targets are already cached.

```powershell
.\package.ps1 -SmokeTest
```

The optional `-SmokeTest` opens the actual app from the extracted Windows x64 ZIP,
checks the window title, and closes it. Omit the switch when building without an
interactive Windows desktop. Archive integrity, launch metadata, app version,
runtime, native architecture, and Linux executable modes are checked on every run.

The script publishes the app self-contained for `win-x64`, `win-arm64`, `linux-x64`,
and `linux-arm64`. Users do not need a separate .NET runtime. The Linux packages
target glibc distributions with the desktop libraries required by Avalonia/X11.
Each ZIP contains a root `metadata.xml` pointing directly to the native apphost;
there are no installer or launcher scripts. Linux ZIPs use Unix file modes even
when built on Windows; use an extractor that preserves these modes.

## Publish a release

1. Set `Version` in `SimpleAppHub.TestApp/SimpleAppHub.TestApp.csproj` for the
   release. The packaging script reads it for the output directory and validation.
   The bundled .NET runtime patch is pinned in `package.ps1`.
2. Run the package command above. For version `1.0.0` the outputs are
   `artifacts/1.0.0/winX-x64.zip`, `winX-arm64.zip`, `linuxX-x64.zip`, and
   `linuxX-arm64.zip`, all in the same directory. The `X` names indicate a
   generic OS version; there is no separate Windows 11 build.
3. Use tag `v1.0.0` for this release and attach all four ZIPs with those exact
   names to the GitHub release. The packaging script does not tag, push, or
   upload anything. Generated `artifacts/`, `bin/`, and `obj/` are ignored by Git.

For example, after pushing the release commit to `main`, run:

```powershell
gh release create v1.0.0 'artifacts/1.0.0/*.zip' --repo zezba9000/SimpleAppHub.TestApp --target (git rev-parse HEAD) --title 'SimpleAppHub.TestApp 1.0.0' --notes 'Portable Windows and Linux test packages.'
```

[SimpleAppHub.Catalogs](https://github.com/zezba9000/SimpleAppHub.Catalogs) points to this repository. Once the GitHub release is published, the hub discovers its platform ZIPs automatically; do not add version-specific URLs to the catalog.
