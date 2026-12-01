# 840Logic-lists

Detection lists used by the 840Logic sweep tools (Remote Access Sweep, Unwanted Browser Sweep, Network Leftover Sweep).
The tools themselves live in a private repository; this repository only holds the lists, so kits can fetch updates without a token.

| File | What it lists |
| --- | --- |
| `lists/remote-tools.txt` | Remote-control and RMM software |
| `lists/pup-browsers.txt` | Unwanted (PUP) browsers and greyware browsers |

The format and pattern rules are written at the top of each file.

## How kits trust a release

Kits only accept a release whose `manifest.txt` is signed by the 840Logic list key, and whose files match the SHA-256 values in that manifest.
The public half of the key is in `keys/`. The private half is kept offline and is never stored in any repository.
A kit also refuses a release with a lower version number than the lists it already has.

Pushing to `main` does not change what kits download. Only a published GitHub Release does, because kits fetch from `releases/latest`.

## Changing a list

1. Edit the file in `lists/`, then run `tools/lint-lists.sh`.
2. Commit and push to `main`. The lint workflow runs again on GitHub.
3. Test it: copy the changed list into a kit's `Lists` folder on a shop machine, then run each tool's self-test and a report-only scan, on Windows and macOS.
4. Release it: `tools/sign-lists.sh <private key>`, then run the `git tag` and `gh release create` commands it prints.
5. Kits pick it up the next time someone uses the launcher's **U. Update lists**, and every new kit build includes it.

## Tools

| Script | Use |
| --- | --- |
| `tools/lint-lists.sh` | Checks every entry: format, valid regex, no unsupported syntax, no pattern that matches everything |
| `tools/sign-lists.sh KEY [VERSION]` | Lints, builds `release/` with the manifest and signature, verifies it |
| `tools/new-signing-key.sh [KEY_PATH]` | One time: creates the key pair (private key outside any repo) |

## License

CC0 1.0. The lists are free to use for anyone.
