# Releasing Interphase

1. Update `VERSION` and `CHANGELOG.md`, then run `./script/update_version_badge.sh`.
2. Run `./script/build_and_run.sh --test` and `./script/build_and_run.sh --build-only` on a Mac.
3. Create a GitHub draft for `v<VERSION>` targeting the tested commit. GitHub supplies the source archives when the release is published.

## Apple Silicon download

Build from the draft’s target commit with `INTERPHASE_CONFIGURATION=release`. Sign `Interphase.app` with your Developer ID Application certificate using `codesign --options runtime --timestamp`.

Archive the signed app with `ditto -c -k --keepParent <app> <zip>`. Submit the ZIP with `xcrun notarytool submit <zip> --keychain-profile Interphase --wait`. Once Apple accepts it, run `xcrun stapler staple <app>` and `xcrun stapler validate <app>`.

Place the app and an `Applications` symlink to `/Applications` in a staging folder. Use `hdiutil create -format UDZO -volname Interphase -srcfolder <folder>` to create `Interphase-<VERSION>-arm64.dmg`, then sign the image with the same certificate and a secure timestamp.

Submit the image with `xcrun notarytool submit <dmg> --keychain-profile Interphase --wait`. Once Apple accepts it, staple and validate the ticket on the image. Verify the contents from a read-only mount and attach the DMG and its SHA-256 checksum to the draft.
