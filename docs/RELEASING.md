# Releasing

GhostMenu follows MenuRemote's process: release-please manages versions, and GitHub Releases hosts the app and its update feed.

## One-time setup

1. In GitHub **Settings → Actions → General**, enable **Allow GitHub Actions to create and approve pull requests**. Squash-merge PRs so their titles become the commits on `main`.
2. Make the repository public before the first release. In-app updates download from GitHub Releases without signing in.
3. Add three Actions secrets:

| Secret | Contents |
| --- | --- |
| `SPARKLE_PRIVATE_KEY` | `Updates/private-key` |
| `SIGNING_IDENTITY_P12` | `Signing/identity.p12`, base64 encoded |
| `SIGNING_IDENTITY_PASSWORD` | `Signing/password` |

The files are in `~/Library/Application Support/GhostMenu/` on the original signing machine. **Back them up securely and never commit them.**

`RELEASE_PLEASE_TOKEN` is optional. Set it to a fine-grained token with Contents, Issues, and Pull requests write access if bot-created PRs need to run checks.

## Ship

| Squash commit / PR title | Version change |
| --- | --- |
| `fix:` / `perf:` | Patch |
| `feat:` | Minor |
| `feat!:` | Major |
| `docs:`, `chore:`, `ci:`, `refactor:`, `test:`, `build:` | No release on their own |

1. Merge a feature or fix into `main`.
2. After the build passes, release-please opens or updates a release PR. The first release is **1.0.0**.
3. Merge that PR. The workflow creates `vX.Y.Z` as a draft, attaches the verified ZIP, checksum, and signed `appcast.xml`, then publishes it.

The release job uses the exact ZIP that the build job checked. It rejects a mismatched version, commit, architecture, checksum, or signing certificate, and never overwrites an existing asset.

If an upload fails, use **Re-run failed jobs**. If `main` has moved on, run `gh workflow run build.yml --ref vX.Y.Z`.

## Signing

There are two separate identities:

- **Update key** (Ed25519). Sparkle uses it to verify each download. Its public half is `Support/SparklePublicKey.txt`.
- **Code signing certificate** (self-signed). macOS ties the Accessibility permission to it, so updates signed with the same certificate keep the permission. Its fingerprint is `Support/SigningCertificate.sha1`.

Replacing the certificate means every user must grant Accessibility again. Replacing the update key means existing installs can't update. The setup scripts, `scripts/setup_update_signing.sh` and `scripts/setup_code_signing.sh`, refuse to do either by accident.

The certificate doesn't satisfy Gatekeeper. That needs a paid Apple Developer ID and notarization.

`scripts/sign_app.sh` puts the certificate in a temporary keychain, makes it searchable while signing, then restores the keychain list and deletes it. Pull requests don't receive any secrets, so their builds are ad-hoc signed and can't be published.

## Local check

```sh
bash scripts/test.sh
bash scripts/package_release.sh
```

Output: `dist/GhostMenu-X.Y.Z-macOS-arm64.zip`, its `.sha256` file, and a signed `dist/appcast.xml` when the update key is available.
