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

## Exactly what changes

On Privacy View 1.02.0001, 20 bytes out of 39,431,144 change in `AMDPrivacyView.exe`:

| Offset | Length | Before | After |
|---|---|---|---|
| `0x11FF790` | 4 bytes | CRC32 of the constants resource | the recalculated CRC32 |
| `0x1712ECE` | 18 bytes | `R*A, G*A, B*A, A);` | `0.0);` followed by 13 spaces |

Two of the 18 bytes in the second range are the same before and after, so 16 of them differ. The rest of the file is untouched: the machine code, imports, version info, manifest and the signature block are byte-for-byte AMD's. The patch adds no DLL, driver, service, startup entry or new process.

| File | SHA-256 |
|---|---|
| Original 1.02.0001 | `e65f422ca6de22c5e82621198de808eb52a2f301088e9a7cc49316ae8d1a6852` |
| Patched | `cb9d71119103dd77cbf90d529b20263fc8b550212d275e8c039d9afb4d554537` |

To compare your files, run `Get-FileHash` on `AMDPrivacyView.exe` and `AMDPrivacyView.exe.bak`.

## The digital signature

The exe carries an Authenticode signature from Eyeware Tech SA, the company that built Privacy View for AMD. It is a block appended to the end of the file that holds a SHA-256 hash of the rest of the file. The patch leaves that block alone, so the signer still shows in Properties > Digital Signatures and in tools like Detect It Easy. Those views only list the signature. Verifying it means recomputing the hash, and after the patch the hash no longer matches. `Get-AuthenticodeSignature` reports the patched exe as `HashMismatch`.

The unpatched exe already fails verification as well. Its certificate was valid from 2021-06-10 to 2024-06-10, and the file was signed without a timestamp (Properties shows "Timestamp: Not available"). Without a timestamp Windows checks the certificate against today's date, so the original reports `UnknownError: A required certificate is not within its validity period`. The patch takes the file from an expired signature to one whose hash does not match. Neither is a valid signature.

## Anti-cheat

The patch does not touch any game. It does not inject code into another process, read or write game memory, load a driver or hook anything. It changes one shader string in a program that already runs outside your games.

The overlay window is not new either. Gaze Highlighter always creates a full-screen, click-through, always-on-top window on your primary monitor to draw the bubble in. The patch keeps the same window; it only draws fully transparent pixels in it. If an anti-cheat tolerated Privacy View with Gaze Highlighter on before, the windows and processes it sees are the same after the patch.

The one visible difference is the failed signature check described above, and the unpatched exe already fails that check.

Anti-cheat vendors do not publish their detection rules, so nobody can promise that one will never flag something. The author has played many games with the patched exe installed and has had no problems. If you would rather not take any chance, `-Restore` puts the original file back.

## Notes

- Some antivirus software may flag an exe whose hash does not match its signature.
- An AMD update to Privacy View replaces the exe. Run the installer again afterwards.
