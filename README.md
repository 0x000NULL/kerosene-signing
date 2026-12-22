# kerosene-signing

Builds and signs `Kerosene.asi` for [Kerosene](https://github.com/ACDevkit/Kerosene), the story mode menu by ACDevkit. Get Kerosene from its [releases](https://github.com/ACDevkit/Kerosene/releases). There is nothing to download here.

## How it works

1. ACDevkit opens an issue titled `sign <full commit ID>`. Issues from anyone else do nothing.
2. The [workflow](.github/workflows/sign.yml) checks that the commit is on Kerosene's `main`, or is what its `signing` branch points to.
3. One job builds `Kerosene.asi` from that commit. It has no access to the certificate.
4. A second job signs the file and never runs it.
5. The issue is closed with the command that downloads the signed file.

The signature's publisher is Ethan Aldrich, who owns the certificate. It shows the file was built here from Kerosene's public source and has not changed since.

To check a file: `gh attestation verify Kerosene.asi -R 0x000NULL/kerosene-signing`
