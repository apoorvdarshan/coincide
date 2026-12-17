# Maintainer release

Run these commands locally on macOS, from the repository root. Use a trusted,
up-to-date checkout of [homebrew-tap](https://github.com/apoorvdarshan/homebrew-tap)
beside this checkout: the command imports its shared `scripts/mac-release.mjs`.
Use Node 22+, npm, current GitHub CLI, Xcode 26+ and the Developer ID Application
certificate. Set `DEVELOPER_ID_APPLICATION` if several identities match.
Authenticate `gh` for both repositories and npm for
`coincide-mail` before publication. Have npm two-factor authentication ready.

1. Choose the approved stable version (X.Y.Z). Update `MARKETING_VERSION` and increment `CURRENT_PROJECT_VERSION` in `Config/Shared.xcconfig`. Set the matching version in `npm/package.json`.
   Commit these changes on `main` and write release notes outside the checkout.
2. Set `VERSION` to that number, without a leading `v`. Check tests, universal build,
   Developer ID signing and npm package contents without notarizing or publishing:
   ```sh
   node scripts/release.mjs --dry-run "$VERSION"
   ```
3. For an authorized release, set `NOTARY_PROFILE` to the local notarytool keychain
   profile, or supply `ASC_KEY_PATH`, `ASC_KEY_ID` and `ASC_ISSUER_ID` securely.
   Prepare once from a clean checkout. This submits to Apple, staples the ticket
   and keeps the exact artifacts and checksums in `dist/release-$VERSION`.
   ```sh
   node scripts/release.mjs --prepare "$VERSION"
   ```
4. Review and commit the generated checksum in `npm/package.json` and the two update feeds in `website/latest.json` and `website/public/latest.json`. Website deployment is separate.
   Push the release commit. Set `NOTES_FILE` to the reviewed notes. Only the
   following command publishes:
   ```sh
   node scripts/release.mjs --publish "$VERSION" "$NOTES_FILE"
   ```
   It rechecks the tests and source, creates a matching tag, verifies the draft
   assets before publishing, publishes the exact npm tarball, then requests a
   scoped tap update if needed. No push or pull request starts this command.
5. Verify the current public release without making changes:
   ```sh
   node scripts/release.mjs --verify "$VERSION"
   ```
   This downloads the GitHub assets and npm tarball, checks the installer and DMG checksum,
   and checks the remote cask version, URL and SHA-256.

If a channel fails, keep the preparation directory and use the same commit,
version and notes. Allow time for registry propagation, check the public version
and retry `--publish` to resume. Matching uploads are reused; a mismatch stops
publication. Investigate a conflicting tag, asset or registry version before
continuing. An incomplete preparation without a receipt must be inspected and
moved aside before preparing again.
