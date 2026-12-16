# Veylor Wallet v0.9.7 (beta)

The first public release of Veylor for macOS, in beta. Veylor is a private
Zcash wallet, a fork of Vizor, with a new neon look and Shielded USD: a
private dollar balance you can bridge to and from shielded ZEC. It's ready
for Zcash's NU8 network upgrade, which activates at mainnet block
**3,685,000**, expected on December 17.

## What's New

- Shielded USD: hold USDC privately on Railgun, beside your shielded ZEC.
- Bridge shielded ZEC to Shielded USD and back. If a bridge can't complete,
  Veylor refunds it. A bridge from ZEC can also pay someone else, privately
  to a Railgun address or in public to an Ethereum address.
- Send Shielded USD to a 0zk address, or withdraw it to an Ethereum address.
- Receive Shielded USD at your 0zk address, or receive USDC on Ethereum at
  your deposit address. Veylor shields deposits while it's open and unlocked.
- Shielded USD payments and bridges appear in Home's recent activity and in
  Activity.
- A new look: true black and neon red, with your balance as a lit sign and
  sync progress as a line of light.
- Automatic updates. Veylor checks for new versions and installs them for
  you, and downloads them over Tor when Tor is on.
- After NU8 activates, you can use the **Post-quantum vault** to protect ZEC
  with quantum-resistant keys, receive ZEC into it, and move ZEC between your
  shielded balance and the vault. It's optional, for software accounts, and
  Keystone with its latest firmware.

## Notes

- This is a beta. Start with small amounts.
- After NU8 activates, Sapling addresses can't receive new funds. Ask the
  recipient for a Unified Address instead.
- For a few minutes around NU8's activation, Veylor holds new sends. Try
  again once it has activated.
- **Vault balances and payments are public on the blockchain**, unlike your
  shielded balance. With **Private queries** on, Veylor won't find incoming
  vault payments by itself.
- Ledger users need the Zcash app 3.12.0 or later to add a Ledger account and
  to sign once NU8 activates.
- Veylor needs macOS 12 or later. Shielded USD needs macOS 14 or later; on
  macOS 12 and 13, Veylor runs without it.
- Shielded USD isn't available for Ledger or Keystone accounts.
- Keep Veylor open, unlocked and visible while a bridge needs it. The bridge
  tells you when you can leave: with "Let the relayer claim for me" on, the
  default, you can leave a bridge to Shielded USD once the market maker
  confirms your deposit.
- Shielded USD uses a public Ethereum RPC. To use your own, set it in
  Settings under Ethereum RPC.
- Shielded USD's first sync can take a while. "Sync history from Anon's
  archive" in Settings, on by default, can shorten it.
- Veylor keeps its own wallet data, apart from Vizor's, so an installed Vizor
  is unaffected. To use an existing wallet in Veylor, restore it from its
  recovery phrase. With both installed, macOS opens `zcash:` links in one of
  them.
- Veylor runs on Zcash mainnet.
