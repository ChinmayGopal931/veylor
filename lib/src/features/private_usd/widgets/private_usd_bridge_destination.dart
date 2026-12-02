import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../../../core/formatting/address_display.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_segmented_control.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/neon_glass_panel.dart';
import '../private_usd_copy.dart';
import '../providers/private_usd_convert_provider.dart';
import 'mobile/private_usd_convert_widgets.dart';
import 'mobile/private_usd_paste_button.dart';

/// The quote and the review use the same recipient. Each surface owns its
/// text controller so the back stack retains its own cursor and focus.
class PrivateUsdBridgeDestination extends StatefulWidget {
  const PrivateUsdBridgeDestination({
    required this.state,
    this.onChanged,
    super.key,
  });

  final PrivateUsdConvertState state;
  final void Function(PrivateUsdPayoutMode, String)? onChanged;

  @override
  State<PrivateUsdBridgeDestination> createState() => _DestinationState();
}

class _DestinationState extends State<PrivateUsdBridgeDestination> {
  late final _address = TextEditingController(text: widget.state.addressText);

  @override
  void didUpdateWidget(PrivateUsdBridgeDestination oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = widget.state.addressText;
    if (_address.text != text) {
      _address.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final l10n = context.l10n;
    final locked = state.isConfirming || widget.onChanged == null;
    final unavailable = state.toPublic && state.publicPayoutAvailable == false;
    final walletAddress = state.quote?.quote.walletAddress;
    final invalid =
        state.addressText.trim().isNotEmpty && state.recipient == null;
    final helper = unavailable
        ? l10n.privateUsdBridgePublicUnavailable
        : state.toPublic
        ? l10n.privateUsdSendWithdrawPublic
        : null;
    void addressChanged(String text) =>
        widget.onChanged?.call(state.payoutMode, text);
    return NeonGlassPanel(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrivateUsdPanelCaption(l10n.privateUsdBridgeDestination),
          const SizedBox(height: AppSpacing.s),
          ExcludeFocus(
            excluding: locked,
            child: IgnorePointer(
              ignoring: locked,
              child: AppSegmentedControl<PrivateUsdPayoutMode>(
                height:
                    (MediaQuery.textScalerOf(context).scale(18) + AppSpacing.md)
                        .clamp(44.0, double.infinity)
                        .toDouble(),
                labelFontWeight: AppFontWeight.regular,
                selected: state.payoutMode,
                selectedBackground: context.colors.background.inverse,
                selectedForeground: context.colors.text.inverse,
                onChanged: (mode) {
                  if (!locked && mode != state.payoutMode) {
                    widget.onChanged?.call(mode, '');
                  }
                },
                segments: [
                  AppSegment(
                    value: PrivateUsdPayoutMode.wallet,
                    label: l10n.privateUsdBridgeWallet,
                  ),
                  AppSegment(
                    value: PrivateUsdPayoutMode.shielded,
                    label: l10n.poolShielded,
                  ),
                  AppSegment(
                    value: PrivateUsdPayoutMode.public,
                    label: l10n.privateUsdBridgePublic,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          if (state.toWallet)
            Text(
              walletAddress == null
                  ? l10n.privateUsdBridgeOwnBalance
                  : truncatedAddress(walletAddress),
              semanticsLabel: walletAddress ?? l10n.privateUsdBridgeOwnBalance,
              style: AppTypography.bodySmall.copyWith(
                color: context.colors.text.secondary,
              ),
            )
          else if (!unavailable)
            AppTextField(
              key: const ValueKey('private_usd_bridge_recipient'),
              controller: _address,
              label: state.toPublic
                  ? l10n.privateUsdSendToWithdraw
                  : l10n.privateUsdSendToPrivate,
              hintText: state.toPublic
                  ? PrivateUsdCopy.sendHintWithdraw
                  : PrivateUsdCopy.sendHintPrivate,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              maxLines: state.toPublic ? 2 : 5,
              multilineVisibleLines: state.toPublic || state.addressText.isEmpty
                  ? 2
                  : 5,
              enabled: !locked,
              tone: invalid
                  ? AppTextFieldTone.destructive
                  : AppTextFieldTone.neutral,
              messageText: invalid
                  ? (state.toPublic
                        ? l10n.privateUsdSendInvalid0x
                        : l10n.privateUsdSendInvalid0zk)
                  : null,
              rightSlot: PrivateUsdPasteButton(
                controller: _address,
                enabled: !locked,
                onPasted: addressChanged,
              ),
              onChanged: addressChanged,
            ),
          if (helper != null) ...[
            if (!unavailable) const SizedBox(height: AppSpacing.xs),
            Text(
              helper,
              style: AppTypography.bodySmall.copyWith(
                color: context.colors.text.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
