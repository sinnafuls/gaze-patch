# gaze-patch

Hides the bubble that AMD Privacy View draws around your gaze point when Gaze Highlighter is on. Gaze Highlighter stays enabled and keeps tracking; only the drawing becomes invisible.

Tested on AMD Privacy View 1.02.0001. Not affiliated with AMD.

## Install

Open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/sinnafuls/gaze-patch/master/install.ps1 | iex
```

Approve the administrator prompt. If Privacy View is running, it is closed, patched and started again. The original exe is kept as `AMDPrivacyView.exe.bak` next to it.

If Privacy View is not in `C:\Program Files\AMD\AMD Privacy View`, download `GazePatch.ps1` and run it from an administrator PowerShell with the exe location:

```powershell
powershell -ExecutionPolicy Bypass -File .\GazePatch.ps1 -Path "D:\Apps\AMD Privacy View\AMDPrivacyView.exe"
```

## Undo

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/sinnafuls/gaze-patch/master/install.ps1))) -Restore
```

This copies `AMDPrivacyView.exe.bak` back over the patched exe.

## How it works

Privacy View is a Python app compiled with Nuitka. The bubble is drawn by an OpenGL shader whose source is stored as text in the exe's constants resource. The script changes the shader's last line from

```glsl
fragColor = vec4(R*A, G*A, B*A, A);
```

to `fragColor = vec4(0.0);`, which makes every pixel transparent. The new line is padded to the same length, so nothing else in the file moves. Nuitka checks a CRC32 of that resource at startup, so the script recalculates it.

The script stops without writing anything if the shader line is missing (another version, or an AMD update changed it), if it is already patched, or if the checksum is not in the expected format.

## Notes

- Patching breaks AMD's digital signature on the exe. Antivirus software may flag it.
- An AMD update to Privacy View replaces the exe. Run the installer again afterwards.
