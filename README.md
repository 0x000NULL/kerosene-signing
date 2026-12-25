# kerosene-signing

Builds and signs `Kerosene.asi` for [Kerosene](https://github.com/ACDevkit/Kerosene), the story mode menu by ACDevkit, and `Kerosene-Installer.exe` for its [installer](https://github.com/ACDevkit/Kerosene-Installer). Get them from their own releases: [Kerosene](https://github.com/ACDevkit/Kerosene/releases), [installer](https://github.com/ACDevkit/Kerosene-Installer/releases). There is nothing to download here.

## How it works

1. ACDevkit opens an issue titled `sign <full commit ID>`. Issues from anyone else do nothing.
2. The [workflow](.github/workflows/sign.yml) checks that the commit is on Kerosene's `main`, or is what its `signing` branch points to.
3. One job builds `Kerosene.asi` from that commit. It has no access to the certificate.
4. A second job signs the file and never runs it.
5. The issue is closed with the command that downloads the signed file.

## The installer

The same steps, with an issue titled `sign-installer <full commit ID>` and its own [workflow](.github/workflows/sign-installer.yml). The commit has to be on the installer's `main`.

The installer carries Kerosene's release ZIPs, so there is one more step. [inspect-installer.ps1](inspect-installer.ps1) opens it without running it. Every program inside has to be signed by this certificate already, with three exceptions:

- SDL's own `SDL3.dll`, which is known by its hash.
- Microsoft's `Microsoft.Web.WebView2.Core.dll` and `WebView2Loader.dll`, which draw the installer's window. They are known by their hashes too.
- `Kerosene.asi`, when the ZIP it is in is the one published in Kerosene's own releases. The signature on the installer does not cover it: check its [SHA256SUMS](https://github.com/ACDevkit/Kerosene/releases) instead.

## The signature

The signature's publisher is Ethan Aldrich, who owns the certificate. It shows the file was built here from public source and has not changed since.

To check a file: `gh attestation verify Kerosene.asi -R 0x000NULL/kerosene-signing` (or `Kerosene-Installer.exe`)
