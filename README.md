# Kallr

**Pronunciation:** /ˈkɑːlər/ (KAHL-er)

A cross-platform local notification service.

## Development

Requires pnpm and the Dart SDK (`^3.14.0`).

| Command                  | Purpose                                          |
| ------------------------ | ------------------------------------------------ |
| `pnpm run test:poc`      | Run the Dart tests of `poc/windows/w1-w7-verify` |
| `pnpm run lint:poc`      | Lint the Dart PoCs under `poc/windows`           |
| `pnpm run check:poc`     | Check Dart formatting of the Dart PoCs           |
| `pnpm run lint:dart`     | Lint Dart code (`apps`, `packages`)              |
| `pnpm run check:dart`    | Check Dart formatting (`apps`, `packages`)       |
| `pnpm run lint:markdown` | Lint Markdown documents                          |

`poc/` holds proof-of-concept code; each Dart PoC has its own `package.json` for its scripts.
