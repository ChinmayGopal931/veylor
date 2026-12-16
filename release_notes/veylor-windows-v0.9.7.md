# Veylor Wallet v0.9.7 for Windows (beta)

Veylor for Windows, in beta: a private Zcash wallet, a fork of Vizor, with a
new neon look and Shielded USD, a private dollar balance you can bridge to and
from shielded ZEC. Every file is built and published by GitHub Actions from
the release's commit, with a signed record of that build. **This is a
mandatory update for Zcash's NU8 network upgrade.** Update before NU8
activates at mainnet block **3,685,000**, expected on December 17, to keep
sending ZEC and bridging.

## What's New

- Veylor is ready for NU8: sends, shielding and bridges keep working once it
  activates. Veylor 0.9.6 and earlier can't send ZEC after that.
- After NU8 activates, you can use the **Post-quantum vault** to protect ZEC
  with quantum-resistant keys, receive ZEC into it, and move ZEC between your
  shielded balance and the vault. It's optional, for software accounts, and
  Keystone with its latest firmware.
- Send can **Unshield and send** to a transparent address when an exchange
  requires deposits from one.

## Improvements

- Swap, Pay and Gift Cards show when you need to wait for confirmations
  before spending your ZEC.
- Home and Activity explain when transaction details are being checked
  privately, why checking stopped, and when amounts may still change.
- Shortened addresses are easier to check across Send, Receive, Swap, Pay and
  Contacts.
- Veylor starts syncing faster, finds new blocks and transactions sooner after
  reconnecting, and switches to faster servers. Zcash Labs' mainnet servers
  are now among them.
- Keystone signing QR codes are larger and clearer.

## Fixes

- Fixed **Max** in Send sometimes ending in an "Insufficient balance" error.
- Fixed a sync failure after a hardware wallet sent to a TEX address with
  **Private queries** on.
- Fixed the sidebar balance sometimes differing from Home's.

## Which file to download

- `Veylor-windows-x64-Setup.exe` is for most PCs.
- `Veylor-windows-arm64-Setup.exe` is for ARM laptops, such as those with a
  Snapdragon processor.

## Check your download

- Compare the file's SHA-256 with its line in `SHA256SUMS`, all 64
  characters. In PowerShell: `Get-FileHash .\Veylor-windows-x64-Setup.exe`
  (Windows shows it in capitals, which doesn't matter). If they differ, don't
  open the file.
- Check where it was built, with GitHub's CLI:
  `gh attestation verify Veylor-windows-x64-Setup.exe --repo ChinmayGopal931/veylor --signer-workflow ChinmayGopal931/veylor/.github/workflows/veylor-windows.yml`.
  It confirms the file was built by this repository's Windows workflow, and
  shows the commit it was built from: the one this release is tagged at.

## Installing

- The installer isn't signed yet, so Windows shows "Windows protected your
  PC". Click **More info**, then **Run anyway**. If your browser warns that
  the file isn't commonly downloaded, keep it, and check it as above.
- Veylor installs for your Windows account, without administrator rights,
  with shortcuts on the Start menu and the desktop.
- On a Windows N or KN edition, add the Media Feature Pack first (in
  Settings, under Optional features): Veylor can't start without Windows's
  media components.

## Notes

- This is a beta. Start with small amounts.
- After NU8 activates, Sapling addresses can't receive new funds. Ask the
  recipient for a Unified Address instead.
- For a few minutes around NU8's activation, Veylor holds new sends. Try
  again once it has activated.
- **Vault balances and payments are public on the blockchain**, unlike your
  shielded balance. Sending from the vault can cost more, especially when it
  combines several deposits. With **Private queries** on, Veylor won't find
  incoming vault payments by itself.
- Ledger users need the Zcash app 3.12.0 or later to add a Ledger account and
  to sign once NU8 activates.
- Once this version has opened your wallet, Veylor 0.9.6 and earlier can't
  read it: don't go back to an older version.
- Public payouts need the relayer to offer them. When it doesn't, Veylor
  says so, and Shielded still works.
- Veylor's repository is now `ChinmayGopal931/veylor`. Releases up to 0.9.5
  were built under its old name, `ChinmayGopal931/vizor-fork`, and verify
  with that name in both places.
- Veylor needs Windows 11, on an x64 or ARM64 PC.
- Veylor on Windows doesn't update itself yet: download new versions from
  veylor.cash.
- Shielded USD runs in Microsoft's WebView2, which comes with Windows 11.
- Shielded USD isn't available for Ledger or Keystone accounts.
- Keep Veylor open, unlocked and in view while a bridge needs it: if it's
  minimised, or your computer locks or sleeps, the bridge pauses until you're
  back. The bridge tells you when you can leave: with "Let the relayer claim
  for me" on, the default, you can leave a bridge to Shielded USD once the
  market maker confirms your deposit.
- If your computer's clock is off, Shielded USD says so: set it to the right
  time.
- Shielded USD uses a public Ethereum RPC. To use your own, set it in
  Settings under Ethereum RPC.
- Shielded USD's first sync can take a while. "Sync history from Anon's
  archive" in Settings, on by default, can shorten it.
- Uninstalling Veylor deletes its wallets from this computer, with their keys.
  Make sure you have each wallet's recovery phrase before you uninstall.
- Veylor keeps its own wallet data, apart from Vizor's, so an installed Vizor
  is unaffected. To use an existing wallet in Veylor, restore it from its
  recovery phrase.
- Veylor runs on Zcash mainnet.
