import '../../../core/l10n/l10n.dart';
import '../../address_book/models/address_book_contact.dart'
    show AddressBookNetwork;
import '../../address_book/models/address_format_validator.dart'
    show isZeroEvmAddress;
import '../../address_scan/domain/address_scan_resolution.dart';
import '../../address_scan/widgets/mobile_address_scan_view.dart'
    show MobileScanOutcome;
import 'private_usd_send.dart';

/// What a scanned code has to be for [mode]'s recipient: a `0zk` address to
/// send privately, a `0x` one to withdraw, as
/// [privateUsdSendDestination] takes typed ones. The Receive sheet shows
/// both kinds as plain strings.
///
/// An `ethereum:` request gives up its recipient
/// ([resolveAddressScan] takes a token transfer's recipient, not the
/// token), but one for a chain other than [chainId] is refused: an address a
/// Polygon request names is not one to withdraw Ethereum USDC to. The other
/// kind of address is refused by name, pointing to the action that takes it.
MobileScanOutcome privateUsdScanOutcome(
  AppLocalizations l10n,
  String raw, {
  required PrivateUsdSendMode mode,
  required int? chainId,
  bool forBridge = false,
  PrivateUsdRailgunAddressCheck isRailgunAddress = privateUsdIsRailgunAddress,
}) {
  final input = raw.trim();
  String address;
  if (_ethereumScheme.hasMatch(input)) {
    final result = resolveAddressScan(
      input,
      network: chainId == null ? null : AddressBookNetwork.ethereum,
      evmChainId: chainId,
    );
    if (result case AddressScanRejected(
      reason: AddressScanRejection.wrongNetwork,
    )) {
      return MobileScanOutcome.rejected(l10n.privateUsdScanOtherNetwork);
    }
    address = result is AddressScanAccepted ? result.address : '';
  } else {
    address = input;
    // Uppercase bech32 fits more efficiently in a QR code. Mixed case must
    // still go through the normal address validation.
    if (address.startsWith('0ZK') && address == address.toUpperCase()) {
      address = address.toLowerCase();
    }
  }
  bool takes(PrivateUsdSendMode action) =>
      privateUsdSendDestination(
        action,
        address,
        isRailgunAddress: isRailgunAddress,
      ) !=
      null;
  if (takes(mode)) return MobileScanOutcome.accepted(address);
  return MobileScanOutcome.rejected(switch (mode) {
    PrivateUsdSendMode.private when takes(PrivateUsdSendMode.withdraw) =>
      forBridge
          ? l10n.privateUsdBridgeScanSelectPublic
          : l10n.privateUsdScanUseWithdraw,
    PrivateUsdSendMode.private => l10n.privateUsdScanNot0zk,
    PrivateUsdSendMode.withdraw when takes(PrivateUsdSendMode.private) =>
      forBridge
          ? l10n.privateUsdBridgeScanSelectShielded
          : l10n.privateUsdScanUseSend,
    PrivateUsdSendMode.withdraw when isZeroEvmAddress(address) =>
      l10n.privateUsdSendZeroAddress,
    PrivateUsdSendMode.withdraw => l10n.privateUsdScanNot0x,
  });
}

final _ethereumScheme = RegExp(r'^(?:ethereum|eth):', caseSensitive: false);
