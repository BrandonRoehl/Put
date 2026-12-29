# Two distribution builds with a Direct Paste feature flag

Put ships both through the Mac App Store (App Sandbox on, Hardened Runtime on, Copy-Only) and as a notarized direct download (App Sandbox off, Hardened Runtime on, optionally Direct Paste). Direct Paste needs Accessibility and `CGEvent` posting, which App Sandbox blocks with no entitlement that re-enables it, so distribution and Direct Paste support are independent build settings. A Copy-Only direct scheme lets us evaluate whether Direct Paste is needed for the app to feel good. In unsupported builds the Enable Direct Paste row stays visible in Settings but is disabled and unwired.

## Considered Options

- Mac App Store only: simplest sandboxing, but Direct Paste is impossible.
- Direct distribution only: Direct Paste always possible, but no App Store channel.
- Chosen: both distribution modes plus an independent Direct Paste build flag and a Copy-Only scheme.
