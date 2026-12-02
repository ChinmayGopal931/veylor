import 'package:flutter/material.dart' show Colors, Dialog, showDialog;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../../../core/formatting/address_display.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/app_form_factor.dart';
import '../../../core/layout/mobile/app_mobile_sheet.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/app_icon_hover_button.dart';
import '../../../core/widgets/app_modal_card.dart';
import '../../../core/widgets/app_segmented_control.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_tooltip.dart';
import '../../../core/widgets/full_address_viewer.dart';
import '../../address_scan/widgets/address_qr_scan_modal.dart';
import '../../address_scan/widgets/mobile_scan_address_row.dart';
import '../models/private_usd_scan.dart';
import '../models/private_usd_send.dart';
import '../private_usd_copy.dart';
import '../providers/private_usd_convert_provider.dart';
import 'mobile/private_usd_logo.dart';
import 'mobile/private_usd_paste_button.dart';
import 'mobile/private_usd_scan_sheet.dart';

typedef _Destination = ({PrivateUsdPayoutMode mode, String address});

/// The receive card's recipient. Editing stays in the modal until applied, so
/// closing it preserves the destination and the reviewed quote.
class PrivateUsdBridgeDestination extends StatelessWidget {
  const PrivateUsdBridgeDestination({
    required this.state,
    required this.chainId,
    this.tokenSymbol = PrivateUsdCopy.usdcSymbol,
    this.onChanged,
    this.isRailgunAddress = privateUsdIsRailgunAddress,
    super.key,
  });

  final PrivateUsdConvertState state;
  final int? chainId;
  final String tokenSymbol;
  final PrivateUsdRailgunAddressCheck isRailgunAddress;
  final void Function(PrivateUsdPayoutMode, String)? onChanged;

  Future<void> _edit(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final editor = _DestinationEditor(
      state: state,
      chainId: chainId,
      tokenSymbol: tokenSymbol,
      isRailgunAddress: isRailgunAddress,
    );
    final choice = kDesktopFormFactor
        ? await _desktopDialog<_Destination>(context, (_) => editor)
        : await showAppMobileSheet<_Destination>(
            context: context,
            builder: (_) => editor,
          );
    if (context.mounted && choice != null) {
      onChanged?.call(choice.mode, choice.address);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final address = state.toWallet
        ? l10n.privateUsdBridgeWallet
        : state.addressText.trim();
    final editable = !state.isConfirming && onChanged != null;
    return Semantics(
      button: true,
      enabled: editable,
      label: l10n.privateUsdBridgeDestination,
      value: address,
      excludeSemantics: true,
      onTap: editable ? () => _edit(context) : null,
      child: IntrinsicWidth(
        child: AppTooltip(
          excludeFromSemantics: true,
          message: l10n.privateUsdBridgeDestination,
          child: AppButton(
            key: const ValueKey('private_usd_bridge_destination'),
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.small,
            minWidth: 0,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
            ),
            leading: AppIcon(
              state.toWallet ? AppIcons.wallet : AppIcons.user,
              size: AppIconSize.medium,
            ),
            trailing: const AppIcon(AppIcons.edit, size: AppIconSize.medium),
            constrainContent: true,
            onPressed: editable ? () => _edit(context) : null,
            child: Text(
              state.toWallet ? address : truncatedAddress(address),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> _desktopDialog<T>(BuildContext context, WidgetBuilder builder) {
  final theme = context.appTheme;
  return showDialog<T>(
    context: context,
    barrierColor: theme.colors.background.neutralScrim,
    builder: (_) => AppTheme(
      data: theme,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(AppSpacing.md),
        child: Builder(builder: builder),
      ),
    ),
  );
}

class _DestinationEditor extends StatefulWidget {
  const _DestinationEditor({
    required this.state,
    required this.chainId,
    required this.tokenSymbol,
    required this.isRailgunAddress,
  });

  final PrivateUsdConvertState state;
  final int? chainId;
  final String tokenSymbol;
  final PrivateUsdRailgunAddressCheck isRailgunAddress;

  @override
  State<_DestinationEditor> createState() => _DestinationEditorState();
}

class _DestinationEditorState extends State<_DestinationEditor> {
  late var _mode = widget.state.toPublic
      ? PrivateUsdSendMode.withdraw
      : PrivateUsdSendMode.private;
  late final _address = TextEditingController(text: widget.state.addressText);

  bool _showFullAddress = false;

  bool get _public => _mode == PrivateUsdSendMode.withdraw;
  bool get _unavailable =>
      _public && widget.state.publicPayoutAvailable == false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _chooseMode(PrivateUsdSendMode mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _showFullAddress = false;
      _address.clear();
    });
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    final l10n = context.l10n;
    final mode = _mode;
    final chain = widget.chainId;
    if (chain == null) return;
    final address = kDesktopFormFactor
        ? await _desktopDialog<String>(
            context,
            (scannerContext) => SingleChildScrollView(
              child: AddressQrScanModal(
                resolve: (raw) async => privateUsdScanOutcome(
                  l10n,
                  raw,
                  mode: mode,
                  chainId: chain,
                  forBridge: true,
                  isRailgunAddress: widget.isRailgunAddress,
                ),
                onAddressScanned: (text) => Navigator.pop(scannerContext, text),
                onCancel: () => Navigator.pop(scannerContext),
              ),
            ),
          )
        : await showPrivateUsdScanSheet(
            context,
            mode: mode,
            chainId: chain,
            forBridge: true,
            isRailgunAddress: widget.isRailgunAddress,
          );
    if (!mounted || address == null) return;
    setState(() {
      _address.value = TextEditingValue(
        text: address,
        selection: TextSelection.collapsed(offset: address.length),
      );
    });
  }

  String? _error(String text) {
    final initial = widget.state;
    if (!initial.toWallet &&
        initial.recipient == null &&
        _public == initial.toPublic &&
        text.isNotEmpty &&
        text == initial.addressText.trim()) {
      return context.l10n.privateUsdBridgeInvalidRecipient;
    }
    return privateUsdRecipientError(
      context.l10n,
      _mode,
      text,
      isRailgunAddress: widget.isRailgunAddress,
    );
  }

  void _apply() {
    final address = _address.text.trim();
    if (_unavailable || address.isEmpty || _error(address) != null) return;
    Navigator.pop<_Destination>(context, (
      mode: _public
          ? PrivateUsdPayoutMode.public
          : PrivateUsdPayoutMode.shielded,
      address: address,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = _address.text.trim();
    final invalid = _error(text);
    final canApply = !_unavailable && text.isNotEmpty && invalid == null;
    final ownAddress = !_public && text.isEmpty && widget.state.toWallet
        ? widget.state.quote?.quote.walletAddress
        : null;
    final addressToVerify = canApply ? text : ownAddress;
    final scan = widget.chainId == null ? null : _scan;
    final logo = PrivateUsdLogo(size: AppIconSize.large, publicPayout: _public);
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSegmentedControl<PrivateUsdSendMode>(
          height: (MediaQuery.textScalerOf(context).scale(18) + AppSpacing.sm)
              .clamp(44.0, double.infinity)
              .toDouble(),
          selected: _mode,
          labelFontWeight: AppFontWeight.regular,
          selectedBackground: colors.background.inverse,
          selectedForeground: colors.text.inverse,
          onChanged: _chooseMode,
          segments: [
            AppSegment(
              value: PrivateUsdSendMode.private,
              label: l10n.poolShielded,
            ),
            AppSegment(
              value: PrivateUsdSendMode.withdraw,
              label: l10n.privateUsdBridgePublic,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (!_unavailable) ...[
          AppTextField(
            key: const ValueKey('private_usd_bridge_recipient'),
            controller: _address,
            label: _public
                ? l10n.privateUsdSendToWithdraw
                : l10n.privateUsdSendToPrivate,
            hintText: _public
                ? PrivateUsdCopy.sendHintWithdraw
                : PrivateUsdCopy.sendHintPrivate,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            textStyle: AppTypography.codeMedium.copyWith(
              color: colors.text.accent,
            ),
            onChanged: (_) => setState(() => _showFullAddress = false),
            onSubmitted: (_) => _apply(),
            tone: invalid == null
                ? AppTextFieldTone.neutral
                : AppTextFieldTone.destructive,
            messageText: invalid,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PrivateUsdPasteButton(
                  controller: _address,
                  onPasted: (_) => setState(() {}),
                ),
                if (kDesktopFormFactor && scan != null)
                  AppIconHoverButton(
                    key: const ValueKey('private_usd_bridge_scan'),
                    icon: AppIcons.qr,
                    semanticLabel: l10n.commonScanQrCodeSentenceCase,
                    tooltip: l10n.commonScanQrCodeSentenceCase,
                    onTap: scan,
                  ),
              ],
            ),
            trailingFitsSlot: true,
            trailingSlotWidth: kDesktopFormFactor && scan != null ? 80 : 48,
          ),
          if (!kDesktopFormFactor && scan != null)
            MobileScanAddressRow(
              key: const ValueKey('private_usd_bridge_scan'),
              onTap: scan,
            ),
        ],
        if (addressToVerify != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('private_usd_bridge_verify'),
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.small,
              leading: const AppIcon(AppIcons.eye, size: AppIconSize.medium),
              onPressed: () =>
                  setState(() => _showFullAddress = !_showFullAddress),
              child: Text(
                ownAddress == null
                    ? l10n.commonFullAddress
                    : l10n.privateUsdBridgeWalletAddress,
              ),
            ),
          ),
          if (_showFullAddress) FullAddressText(address: addressToVerify),
        ],
        if (_public) ...[
          if (!_unavailable) const SizedBox(height: AppSpacing.xs),
          Text(
            _unavailable
                ? l10n.privateUsdBridgePublicUnavailableChoice(
                    widget.tokenSymbol,
                  )
                : l10n.privateUsdBridgePublicInfo(widget.tokenSymbol),
            style: AppTypography.bodySmall.copyWith(
              color: colors.text.secondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: AppButton(
                key: const ValueKey('private_usd_bridge_own'),
                constrainContent: true,
                growWithContent: true,
                minWidth: 0,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                ),
                variant: AppButtonVariant.secondary,
                leading: const AppIcon(
                  AppIcons.wallet,
                  size: AppIconSize.medium,
                ),
                onPressed: () => Navigator.pop<_Destination>(context, (
                  mode: PrivateUsdPayoutMode.wallet,
                  address: '',
                )),
                child: Text(l10n.privateUsdBridgeWallet),
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: AppButton(
                key: const ValueKey('private_usd_bridge_apply'),
                constrainContent: true,
                growWithContent: true,
                minWidth: 0,
                onPressed: canApply ? _apply : null,
                child: Text(l10n.commonDone),
              ),
            ),
          ],
        ),
      ],
    );
    if (!kDesktopFormFactor) {
      return MobileModalScaffold(
        title: l10n.privateUsdBridgeDestination,
        leading: logo,
        onClose: () => Navigator.pop(context),
        child: body,
      );
    }
    return AppModalCard(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                logo,
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l10n.privateUsdBridgeDestination,
                    style: AppTypography.headlineSmall.copyWith(
                      color: colors.text.accent,
                    ),
                  ),
                ),
                AppIconHoverButton(
                  icon: AppIcons.cancel,
                  semanticLabel: l10n.commonClose,
                  tooltip: l10n.commonClose,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        ),
      ),
    );
  }
}
