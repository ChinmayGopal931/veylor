import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../keystone/widgets/keystone_bonsai_keys_dialog.dart';
import '../../../../providers/quantum_safe_discovery_provider.dart';
import '../../../../../main.dart' show log;
import '../../../../core/feedback/app_haptics.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/config/network_config.dart'
    show kZcashDefaultCurrencyTicker;
import '../../../../core/layout/mobile/mobile_top_nav.dart';
import '../../../../core/layout/mobile/mobile_window_policy.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_icon.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/mobile/neon_switch_tabs.dart';
import '../../../../core/widgets/untranslated_details.dart';
import '../../../../providers/account_provider.dart';
import '../../../../providers/receive_address_provider.dart';
import '../../../../providers/sync_provider.dart';
import '../../../quantum_safe/quantum_safe_navigation.dart';
import '../../widgets/ledger_receive_prompt.dart';
import '../../widgets/mobile/receive_address_info_sheet.dart';
import '../../widgets/mobile/receive_qr_frame.dart';
import '../../widgets/receive_address_widgets.dart';
import '../../widgets/receive_selection_motion.dart';
import '../../widgets/transparent_receive_selector.dart';
import 'mobile_receive_request_screen.dart';

bool _shouldRefreshTransparentAddressAfterSyncUpdate(
  SyncState previous,
  SyncState next,
) {
  final completedAt = next.lastSyncCompletedAt;
  final failedAt = next.lastSyncFailedAt;

  return (previous.isSyncing && !next.isSyncing) ||
      (completedAt != null && completedAt != previous.lastSyncCompletedAt) ||
      (failedAt != null && failedAt != previous.lastSyncFailedAt);
}

/// Mobile receive screen — Figma `Receive` (4514:110524) in the neon look:
/// pool tabs, the QR in a lit frame with the renew control set into its
/// bottom edge, the account as a red caption over the compact address line,
/// and share/copy actions, composed from the shared receive widgets. Where
/// the post-quantum vault can receive, Transparent's Legacy / Post-quantum
/// switch sits on its code's frame where Shielded has the renew control.
class MobileReceiveScreen extends ConsumerStatefulWidget {
  /// Route-local cap; the shell still limits ordinary mobile pages to 440.
  static const maximumWideWidth = 640.0;

  const MobileReceiveScreen({
    this.initialType = ReceiveAddressType.shielded,
    this.initialTransparentKind = TransparentReceiveKind.quantumSafe,
    super.key,
  });

  final ReceiveAddressType initialType;
  final TransparentReceiveKind initialTransparentKind;

  @override
  ConsumerState<MobileReceiveScreen> createState() =>
      _MobileReceiveScreenState();
}

class _MobileReceiveScreenState extends ConsumerState<MobileReceiveScreen> {
  late ReceiveAddressType _selectedType;
  late final PageController _pageController;
  // Keep the pager and its QR bitmaps mounted when it moves between columns.
  final _qrPagerKey = GlobalKey();
  String? _shieldedAddress;
  String? _transparentAddress;
  bool _renewing = false;
  String? _activeAccountUuid;
  int _addressGeneration = 0;
  TransparentReceiveKind _transparentKind = TransparentReceiveKind.quantumSafe;
  bool get _supportsQuantumSafe =>
      ref.read(quantumSafeReceiveAvailableProvider);
  bool get _usesQuantumSafe =>
      _supportsQuantumSafe &&
      _transparentKind == TransparentReceiveKind.quantumSafe;
  AsyncValue<String> get _quantumAddress {
    final account = ref.read(accountProvider).value?.activeAccountUuid;
    return _usesQuantumSafe && account != null
        ? ref.read(bonsaiReceiveAddressProvider(account))
        : const AsyncLoading();
  }

  String get _transparentReceiver => _usesQuantumSafe
      ? _quantumAddress.value ?? ''
      : _transparentAddress ?? '';
  bool get _quantumLoading =>
      _usesQuantumSafe &&
      _quantumAddress.isLoading &&
      !_quantumAddress.hasValue;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    _transparentKind = widget.initialTransparentKind;
    _pageController = PageController(initialPage: _selectedType.index);
    unawaited(_loadAddresses());
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    final accountState = ref.read(accountProvider).value;
    final accountUuid = accountState?.activeAccountUuid;
    final generation = ++_addressGeneration;
    _activeAccountUuid = accountUuid;
    setState(() {
      _renewing = false;
      _shieldedAddress = accountState?.activeAddress;
      _transparentAddress = accountUuid == null
          ? null
          : ref
                .read(receiveAddressServiceProvider)
                .getCachedTransparentAddress(accountUuid);
    });
    bool current() =>
        mounted &&
        generation == _addressGeneration &&
        ref.read(accountProvider).value?.activeAccountUuid == accountUuid;
    if (accountUuid == null) {
      if (!current()) return;
      setState(() {
        _shieldedAddress = '';
        _transparentAddress = '';
      });
      return;
    }

    final service = ref.read(receiveAddressServiceProvider);
    Future<void> preloadTransparent() async {
      try {
        final transparent = await service.loadTransparentReceiveAddress(
          accountUuid: accountUuid,
        );
        if (!current()) return;
        setState(() => _transparentAddress = transparent);
      } catch (e) {
        log('MobileReceive: ERROR loading transparent address: $e');
        if (!current()) return;
        setState(() => _transparentAddress ??= '');
      }
    }

    // A slow Shielded read must not delay the public address prefetch.
    unawaited(preloadTransparent());
    try {
      final shielded = await service.loadShieldedAddress(
        accountUuid: accountUuid,
        currentShieldedAddress: accountState?.activeAddress,
      );
      if (!current()) return;
      setState(() => _shieldedAddress = shielded);
    } catch (e) {
      log('MobileReceive: ERROR loading shielded address: $e');
      if (!current()) return;
      setState(() => _shieldedAddress ??= '');
    }
  }

  Future<void> _refreshTransparentReceiveAddressAfterSync() async {
    final accountUuid = ref.read(accountProvider).value?.activeAccountUuid;
    if (accountUuid == null) return;

    try {
      final address = await ref
          .read(receiveAddressServiceProvider)
          .loadTransparentReceiveAddress(accountUuid: accountUuid);
      if (!mounted) return;
      if (ref.read(accountProvider).value?.activeAccountUuid != accountUuid) {
        return;
      }
      if (_transparentAddress == address) return;

      setState(() => _transparentAddress = address);
    } catch (e) {
      log('MobileReceive: ERROR refreshing transparent address after sync: $e');
    }
  }

  String get _selectedAddress => _addressFor(_selectedType);

  bool get _isShielded => _selectedType == ReceiveAddressType.shielded;

  /// Transparent's receiver is the vault's or the legacy one, as chosen.
  String _addressFor(ReceiveAddressType type) => switch (type) {
    ReceiveAddressType.shielded => _shieldedAddress ?? '',
    ReceiveAddressType.transparent => _transparentReceiver,
  };

  bool _loadingFor(ReceiveAddressType type) => switch (type) {
    ReceiveAddressType.shielded => _shieldedAddress == null,
    ReceiveAddressType.transparent =>
      _usesQuantumSafe ? _quantumLoading : _transparentAddress == null,
  };

  void _selectType(ReceiveAddressType type) {
    if (_selectedType == type) return;
    setState(() => _selectedType = type);
    if (!_pageController.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(type.index);
    } else {
      unawaited(
        _pageController.animateToPage(
          type.index,
          duration: ReceiveSelectionMotion.duration,
          curve: ReceiveSelectionMotion.curve,
        ),
      );
    }
  }

  void _selectTransparentKind(TransparentReceiveKind kind) {
    if (_transparentKind == kind) return;
    unawaited(AppHaptics.selection());
    setState(() => _transparentKind = kind);
  }

  double get _page {
    final attached = _pageController.hasClients;
    return attached && _pageController.position.haveDimensions
        ? _pageController.page!
        : _selectedType.index.toDouble();
  }

  // The chip follows the pager, so a swipe moves both together.
  Widget _buildTabs({required double width}) => AnimatedBuilder(
    animation: _pageController,
    builder: (context, _) => ReceiveTabs(
      width: width,
      height: _MobileReceiveMetrics.tabsHeight,
      iconSize: _MobileReceiveMetrics.tabsIconSize,
      iconGap: AppSpacing.xs,
      labelStyle: AppTypography.labelLarge,
      labelFontWeight: FontWeight.w500,
      alwaysDarkSelected: true,
      selectedType: _selectedType,
      position: _page,
      onChanged: _selectType,
    ),
  );

  Widget _buildAddressSummary({
    required String accountName,
    required bool reserveNote,
    bool adaptive = false,
  }) => _ReceiveAddressSummary(
    adaptive: adaptive,
    accountName: accountName,
    type: _selectedType,
    address: _selectedAddress,
    quantumSafe: !_isShielded && _usesQuantumSafe,
    reserveNote: reserveNote,
    onShowHelp: _showAbout,
  );

  void _handlePageChanged(int page) {
    final type = ReceiveAddressType.values[page];
    if (_selectedType == type) return;
    // A swipe switches the pool without the tabs, so it ticks here; a tap
    // already ticked in the tabs and set the type before the pager moved.
    unawaited(AppHaptics.selection());
    setState(() => _selectedType = type);
  }

  Future<void> _renewShieldedAddress() async {
    if (_renewing) return;
    final accountUuid = ref.read(accountProvider).value?.activeAccountUuid;
    if (accountUuid == null) return;
    final generation = _addressGeneration;
    bool current() =>
        mounted &&
        generation == _addressGeneration &&
        ref.read(accountProvider).value?.activeAccountUuid == accountUuid;
    setState(() => _renewing = true);
    try {
      final address = await ref
          .read(receiveAddressServiceProvider)
          .renewShieldedAddress(accountUuid: accountUuid);
      if (!current()) return;
      setState(() => _shieldedAddress = address);
    } catch (e) {
      log('MobileReceive: ERROR renewing shielded address: $e');
      if (!mounted || !current()) return;
      showAppToast(context, context.l10n.receiveRenewAddressError);
    } finally {
      if (current()) setState(() => _renewing = false);
    }
  }

  Future<void> _copyAddress() async {
    final address = _selectedAddress;
    if (address.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: address));
    unawaited(AppHaptics.copy());
    if (!mounted) return;
    showAppToast(context, context.l10n.commonAddressCopied);
  }

  /// [anchor] is the share button, which places the share sheet's popover on
  /// iPad.
  Future<void> _shareAddress(BuildContext anchor) async {
    final address = _selectedAddress;
    if (address.isEmpty) return;
    final box = anchor.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: address,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showAppToast(context, context.l10n.receiveShareFailed);
    }
  }

  void _openRequest() {
    // Snapshotted here: renewing the shielded address or swiping to the other
    // pool behind the page must not repoint a link being handed out.
    final address = _selectedAddress;
    if (address.isEmpty) return;
    unawaited(openReceiveRequest(context, address: address));
  }

  void _showAbout() {
    if (!_isShielded && _usesQuantumSafe) {
      unawaited(context.push(kQuantumSafeHowItWorksRoute));
    } else {
      unawaited(showReceiveAddressInfoSheet(context, _selectedType));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncProvider, (previous, next) {
      final previousState = previous?.asData?.value;
      final nextState = next.asData?.value;
      if (previousState != null &&
          nextState != null &&
          _shouldRefreshTransparentAddressAfterSyncUpdate(
            previousState,
            nextState,
          )) {
        unawaited(_refreshTransparentReceiveAddressAfterSync());
      }
    });

    ref.listen(accountProvider, (_, next) {
      if (next.value?.activeAccountUuid != _activeAccountUuid) {
        _transparentKind = TransparentReceiveKind.quantumSafe;
        unawaited(_loadAddresses());
      }
    });
    final supportsQuantumSafe = ref.watch(quantumSafeReceiveAvailableProvider);
    final account = ref.watch(accountProvider).value?.activeAccountUuid;
    final quantumAddress = supportsQuantumSafe && account != null
        ? ref.watch(bonsaiReceiveAddressProvider(account))
        : const AsyncValue<String>.loading();
    final activeAccount = ref.watch(accountProvider).value?.activeAccount;
    final accountName = activeAccount?.name ?? '';
    final scanOptimizedQr = activeAccount?.isKeystone ?? false;

    final quantumError = account != null && _usesQuantumSafe
        ? quantumAddress.error
        : null;
    final ledgerPrompt =
        account != null &&
            quantumError != null &&
            activeAccount?.isLedger == true
        ? LedgerReceivePrompt(
            error: quantumError,
            onPrepare: () => unawaited(
              ref
                  .read(bonsaiReceiveAddressProvider(account).notifier)
                  .retryAddress(),
            ),
          )
        : null;
    final needsKeys = quantumError is KeystoneBonsaiKeysNeeded;
    // Until a hardware wallet provides the vault's address, its prompt takes
    // the code's place and its step takes the actions'.
    final transparentSetup = needsKeys
        ? const _KeystoneAddressSetup()
        : ledgerPrompt;
    final quantumSelected = !_isShielded && _usesQuantumSafe;
    final setup = !quantumSelected
        ? null
        : ledgerPrompt != null
        ? ledgerPrompt.action(context)
        : needsKeys && account != null
        ? KeystoneKeyRequestButton.receive(accountUuid: account)
        : null;
    // The QR plate already shows the address load error.
    final retry =
        account != null &&
            quantumSelected &&
            quantumError != null &&
            !needsKeys &&
            ledgerPrompt == null
        ? _ReceiveQuantumRetry(
            details: quantumError.toString(),
            onRetry: () =>
                ref.invalidate(bonsaiReceiveAddressProvider(account)),
          )
        : null;

    final colors = context.colors;
    final l10n = context.l10n;
    final copyLabel = _isShielded
        ? l10n.commonCopyShieldedAddress
        : _usesQuantumSafe
        ? l10n.receiveCopyPostQuantumAddress
        : l10n.receiveCopyTransparentAddress;
    final shareLabel = _isShielded
        ? l10n.receiveShareShieldedAddress
        : _usesQuantumSafe
        ? l10n.receiveSharePostQuantumAddress
        : l10n.receiveShareTransparentAddress;
    final qrPager = _buildQrPager(
      scanOptimizedQr: scanOptimizedQr,
      supportsQuantumSafe: supportsQuantumSafe,
      quantumAddress: quantumAddress.value ?? '',
      transparentSetup: transparentSetup,
    );

    if (MobileWindowPolicyScope.of(context).usesWideLayout) {
      return _buildWide(
        context,
        accountName: accountName,
        qrPager: qrPager,
        reserveNote: supportsQuantumSafe,
        setup: setup,
        retry: retry,
        copyLabel: copyLabel,
        shareLabel: shareLabel,
      );
    }

    return Scaffold(
      backgroundColor: colors.background.window,
      body: AppToastHost(
        child: SafeArea(
          child: Column(
            children: [
              MobileTopNav.back(
                title: context.l10n.receiveTitle(kZcashDefaultCurrencyTicker),
                height: _MobileReceiveMetrics.topNavHeight,
                onBack: () => context.pop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    kMobilePageMargin,
                    AppSpacing.s,
                    kMobilePageMargin,
                    AppSpacing.md,
                  ),
                  children: [
                    const SizedBox(height: _MobileReceiveMetrics.topGap),
                    Center(
                      child: _buildTabs(width: _MobileReceiveMetrics.tabsWidth),
                    ),
                    const SizedBox(height: _MobileReceiveMetrics.tabsToQrGap),
                    Center(child: qrPager),
                    const SizedBox(
                      height: _MobileReceiveMetrics.qrToAddressGap,
                    ),
                    Center(
                      child: _buildAddressSummary(
                        accountName: accountName,
                        reserveNote: supportsQuantumSafe,
                      ),
                    ),
                    if (retry != null) ...[
                      const SizedBox(height: AppSpacing.s),
                      retry,
                    ],
                    const SizedBox(height: AppSpacing.base),
                    Center(
                      child: SizedBox(
                        key: const ValueKey('mobile_receive_actions'),
                        width: _MobileReceiveMetrics.buttonStackWidth,
                        child:
                            setup ??
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: AppButton(
                                        key: const ValueKey(
                                          'mobile_receive_copy',
                                        ),
                                        expand: true,
                                        constrainContent: true,
                                        height:
                                            _MobileReceiveMetrics.buttonHeight,
                                        variant: _isShielded
                                            ? AppButtonVariant.primary
                                            : AppButtonVariant.secondary,
                                        onPressed: _selectedAddress.isEmpty
                                            ? null
                                            : () => unawaited(_copyAddress()),
                                        leading: const AppIcon(
                                          AppIcons.copy,
                                          size: _MobileReceiveMetrics
                                              .buttonIconSize,
                                        ),
                                        child: Text(
                                          l10n.commonCopyAddress,
                                          semanticsLabel: copyLabel,
                                          style: AppTypography.labelMedium,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    // Sharing is familiar as an icon; the
                                    // request gets its own visible label on
                                    // the row below.
                                    SizedBox(
                                      width: _MobileReceiveMetrics.buttonHeight,
                                      height:
                                          _MobileReceiveMetrics.buttonHeight,
                                      child: Semantics(
                                        button: true,
                                        label: shareLabel,
                                        child: Builder(
                                          builder: (anchor) => AppButton(
                                            key: const ValueKey(
                                              'mobile_receive_share',
                                            ),
                                            minWidth: _MobileReceiveMetrics
                                                .buttonHeight,
                                            height: _MobileReceiveMetrics
                                                .buttonHeight,
                                            contentPadding: EdgeInsets.zero,
                                            variant: AppButtonVariant.secondary,
                                            onPressed: _selectedAddress.isEmpty
                                                ? null
                                                : () => unawaited(
                                                    _shareAddress(anchor),
                                                  ),
                                            child: const AppIcon(
                                              AppIcons.share,
                                              size: _MobileReceiveMetrics
                                                  .buttonIconSize,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.s),
                                _RequestTextButton(
                                  key: const ValueKey('mobile_receive_request'),
                                  label: context.l10n.receiveRequestButton(
                                    kZcashDefaultCurrencyTicker,
                                  ),
                                  enabled: _selectedAddress.isNotEmpty,
                                  onTap: _openRequest,
                                ),
                              ],
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A pool's code, or what stands in for it.
  Widget _buildPlate(
    ReceiveAddressType type, {
    required bool scanOptimizedQr,
    required bool supportsQuantumSafe,
    required String quantumAddress,
    required Widget? transparentSetup,
  }) {
    if (type == ReceiveAddressType.transparent) {
      if (transparentSetup != null) {
        return _ReceiveSetupPlate(child: transparentSetup);
      }
      if (supportsQuantumSafe) {
        return _TransparentCodes(
          legacyAddress: _transparentAddress ?? '',
          quantumAddress: quantumAddress,
          quantumSafe: _usesQuantumSafe,
          loading: _loadingFor(type),
          scanOptimizedQr: scanOptimizedQr,
        );
      }
    }
    return ReceiveQrSurface(
      address: _addressFor(type),
      size: _MobileReceiveMetrics.qrSize,
      paddingX: _MobileReceiveMetrics.qrPaddingX,
      paddingY: _MobileReceiveMetrics.qrPaddingY,
      type: type,
      badgeSize: _MobileReceiveMetrics.qrBadgeSize,
      scanOptimized: scanOptimizedQr,
      loading: _loadingFor(type),
    );
  }

  Widget _buildQrPager({
    required bool scanOptimizedQr,
    required bool supportsQuantumSafe,
    required String quantumAddress,
    required Widget? transparentSetup,
  }) => SizedBox(
    key: _qrPagerKey,
    width: _MobileReceiveMetrics.qrFrameWidth,
    height:
        _MobileReceiveMetrics.qrFrameGap + _MobileReceiveMetrics.qrCodeHeight,
    // The frame stays put and the codes slide through it; its glow is free
    // to spill past the pager's edges.
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 0,
          top: 0,
          width: _MobileReceiveMetrics.qrFrameWidth,
          height: _MobileReceiveMetrics.qrFrameHeight,
          child: IgnorePointer(child: ReceiveQrFrame()),
        ),
        Positioned(
          left: _MobileReceiveMetrics.qrFrameGap,
          top: _MobileReceiveMetrics.qrFrameGap,
          width: _MobileReceiveMetrics.qrWrapWidth,
          height: _MobileReceiveMetrics.qrCodeHeight,
          child: PageView(
            key: const ValueKey('mobile_receive_qr_pager'),
            controller: _pageController,
            // Builds the other pool's code ahead so a switch never waits on it.
            allowImplicitScrolling: true,
            onPageChanged: _handlePageChanged,
            children: [
              for (final type in ReceiveAddressType.values)
                _ReceiveQrPage(
                  key: ValueKey('mobile_receive_qr_${type.name}'),
                  type: type,
                  plate: _buildPlate(
                    type,
                    scanOptimizedQr: scanOptimizedQr,
                    supportsQuantumSafe: supportsQuantumSafe,
                    quantumAddress: quantumAddress,
                    transparentSetup: transparentSetup,
                  ),
                  renewing: _renewing,
                  onRenew: () => unawaited(_renewShieldedAddress()),
                  kindSwitch:
                      type == ReceiveAddressType.transparent &&
                          supportsQuantumSafe
                      ? _TransparentKindSwitch(
                          selected: _transparentKind,
                          onChanged: _selectTransparentKind,
                        )
                      : null,
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildWide(
    BuildContext context, {
    required String accountName,
    required Widget qrPager,
    required bool reserveNote,
    required Widget? setup,
    required Widget? retry,
    required String copyLabel,
    required String shareLabel,
  }) => Scaffold(
    backgroundColor: context.colors.background.window,
    body: AppToastHost(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final split =
                constraints.maxWidth >= _MobileReceiveMetrics.minimumSplitWidth;
            // A narrow wide-window pane still fits the unchanged framed card.
            final horizontalPadding = math.min(
              AppSpacing.sm,
              math.max(
                0.0,
                (constraints.maxWidth - _MobileReceiveMetrics.qrFrameWidth) / 2,
              ),
            );
            final details = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildAddressSummary(
                  accountName: accountName,
                  reserveNote: reserveNote,
                  adaptive: true,
                ),
                if (retry != null) ...[
                  const SizedBox(height: AppSpacing.s),
                  retry,
                ],
                const SizedBox(height: AppSpacing.md),
                _buildWideActions(
                  setup: setup,
                  copyLabel: copyLabel,
                  shareLabel: shareLabel,
                ),
              ],
            );
            return SingleChildScrollView(
              key: const ValueKey('mobile_receive_wide_scroll'),
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                0,
                horizontalPadding,
                AppSpacing.md,
              ),
              child: Column(
                children: [
                  MobileTopNav.back(
                    title: context.l10n.receiveTitle(
                      kZcashDefaultCurrencyTicker,
                    ),
                    height: _MobileReceiveMetrics.topNavHeight,
                    onBack: () => context.pop(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _buildTabs(
                    width: math.min(
                      _MobileReceiveMetrics.tabsWidth,
                      constraints.maxWidth - horizontalPadding * 2,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (split)
                    Row(
                      key: const ValueKey('mobile_receive_split'),
                      children: [
                        qrPager,
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: details),
                      ],
                    )
                  else
                    Column(
                      key: const ValueKey('mobile_receive_stacked'),
                      children: [
                        qrPager,
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: _MobileReceiveMetrics.buttonStackWidth,
                          child: details,
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _buildWideActions({
    required Widget? setup,
    required String copyLabel,
    required String shareLabel,
  }) {
    if (setup != null) {
      return SizedBox(
        key: const ValueKey('mobile_receive_actions'),
        width: double.infinity,
        child: setup,
      );
    }
    final l10n = context.l10n;
    final enabled = _selectedAddress.isNotEmpty;
    const labelStyle = AppTypography.labelMedium;
    return Column(
      key: const ValueKey('mobile_receive_actions'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          key: const ValueKey('mobile_receive_copy'),
          expand: true,
          constrainContent: true,
          growWithContent: true,
          height: _MobileReceiveMetrics.buttonHeight,
          variant: _isShielded
              ? AppButtonVariant.primary
              : AppButtonVariant.secondary,
          onPressed: enabled ? () => unawaited(_copyAddress()) : null,
          leading: const AppIcon(
            AppIcons.copy,
            size: _MobileReceiveMetrics.buttonIconSize,
          ),
          child: Text(
            l10n.commonCopyAddress,
            semanticsLabel: copyLabel,
            textAlign: TextAlign.center,
            style: labelStyle,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Builder(
          builder: (anchor) => AppButton(
            key: const ValueKey('mobile_receive_share'),
            expand: true,
            constrainContent: true,
            growWithContent: true,
            height: _MobileReceiveMetrics.buttonHeight,
            variant: AppButtonVariant.secondary,
            onPressed: enabled ? () => unawaited(_shareAddress(anchor)) : null,
            leading: const AppIcon(
              AppIcons.share,
              size: _MobileReceiveMetrics.buttonIconSize,
            ),
            child: Text(
              l10n.receiveShareAddress,
              semanticsLabel: shareLabel,
              textAlign: TextAlign.center,
              style: labelStyle,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        AppButton(
          key: const ValueKey('mobile_receive_request'),
          expand: true,
          constrainContent: true,
          growWithContent: true,
          height: _MobileReceiveMetrics.buttonHeight,
          variant: AppButtonVariant.ghost,
          onPressed: enabled ? _openRequest : null,
          child: Text(
            l10n.receiveRequestButton(kZcashDefaultCurrencyTicker),
            textAlign: TextAlign.center,
            style: labelStyle,
          ),
        ),
      ],
    );
  }
}

abstract final class _MobileReceiveMetrics {
  // 292px QR + 16px gap + 220px actions + 16px padding on each side. The
  // frame's edges come out of the actions' share.
  static const minimumSplitWidth = 560.0;
  static const topNavHeight = 74.0;
  static const topGap = 16.5;
  static const tabsWidth = 320.0;
  static const tabsHeight = 44.0;
  static const tabsIconSize = 20.0;

  /// To the frame's top edge; the code's plate sits one frame gap below it.
  static const tabsToQrGap = 24.0;

  static const qrWrapWidth = 292.0;
  static const qrCodeHeight = 340.0;
  static const qrSize = 260.0;
  static const qrPaddingX = 16.0;
  static const qrPaddingY = 24.0;
  static const qrPlateHeight = qrSize + qrPaddingY * 2;
  static const qrBadgeSize = 54.26;

  /// The lit frame around the plate.
  static const qrFrameGap = kReceiveQrFrameGap;
  static const qrFrameWidth = qrWrapWidth + qrFrameGap * 2;
  static const qrFrameHeight = qrPlateHeight + qrFrameGap * 2;

  /// Centred on the frame's bottom edge.
  static const renewTop = qrPlateHeight + qrFrameGap - renewSize / 2;
  static const renewSize = 48.0;

  /// Centred on the frame's bottom edge, like the renew control.
  static const kindSwitchTop =
      qrPlateHeight + qrFrameGap - kindSwitchHeight / 2;
  static const kindSwitchWidth = 232.0;
  static const kindSwitchHeight = 36.0;

  static const qrToAddressGap = 24.0;
  static const addressWidth = 288.0;
  static const addressHeight = 70.0;
  static const accountNameHeight = 26.0;
  static const addressLineHeight = 40.0;

  static const buttonStackWidth = 300.0;
  static const buttonHeight = AppButtonSizing.largeHeight;
  static const buttonIconSize = 20.0;
}

abstract final class _MobileReceiveMotion {
  /// The vault note's fade as Transparent's receiver changes.
  static const noteFade = Duration(milliseconds: 160);
}

class _ReceiveQrPage extends StatelessWidget {
  const _ReceiveQrPage({
    required this.type,
    required this.plate,
    required this.renewing,
    required this.onRenew,
    this.kindSwitch,
    super.key,
  });

  final ReceiveAddressType type;

  /// The code on its plate, or what stands in for it.
  final Widget plate;
  final bool renewing;
  final VoidCallback onRenew;

  /// Transparent's Legacy / Post-quantum switch.
  final Widget? kindSwitch;

  bool get _isShielded => type == ReceiveAddressType.shielded;

  @override
  Widget build(BuildContext context) {
    final kindSwitch = this.kindSwitch;
    return SizedBox(
      width: _MobileReceiveMetrics.qrWrapWidth,
      height: _MobileReceiveMetrics.qrCodeHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned(top: 0, child: plate),
          if (_isShielded)
            Positioned(
              top: _MobileReceiveMetrics.renewTop,
              child: ReceiveRenewButton(
                renewing: renewing,
                size: _MobileReceiveMetrics.renewSize,
                onTap: onRenew,
              ),
            ),
          if (kindSwitch != null)
            Positioned(
              top: _MobileReceiveMetrics.kindSwitchTop,
              child: kindSwitch,
            ),
        ],
      ),
    );
  }
}

/// Transparent's two receivers, the legacy address and the vault's. The
/// chosen one renders first and the other then renders out of sight, so a
/// switch between them never waits on a code.
class _TransparentCodes extends StatefulWidget {
  const _TransparentCodes({
    required this.legacyAddress,
    required this.quantumAddress,
    required this.quantumSafe,
    required this.loading,
    required this.scanOptimizedQr,
  });

  final String legacyAddress;
  final String quantumAddress;

  /// The vault's receiver is the chosen one.
  final bool quantumSafe;

  /// The chosen receiver's address is still on its way.
  final bool loading;
  final bool scanOptimizedQr;

  @override
  State<_TransparentCodes> createState() => _TransparentCodesState();
}

class _TransparentCodesState extends State<_TransparentCodes> {
  bool _preload = false;

  void _ready() {
    if (mounted && !_preload) setState(() => _preload = true);
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: widget.quantumSafe ? 1 : 0,
    children: [
      for (final quantumSafe in [false, true])
        if (_preload || quantumSafe == widget.quantumSafe)
          ReceiveQrSurface(
            address: quantumSafe ? widget.quantumAddress : widget.legacyAddress,
            size: _MobileReceiveMetrics.qrSize,
            paddingX: _MobileReceiveMetrics.qrPaddingX,
            paddingY: _MobileReceiveMetrics.qrPaddingY,
            type: ReceiveAddressType.transparent,
            badgeSize: _MobileReceiveMetrics.qrBadgeSize,
            quantumSafe: quantumSafe,
            scanOptimized: widget.scanOptimizedQr,
            loading: quantumSafe == widget.quantumSafe && widget.loading,
            onReady: _ready,
          )
        else
          const SizedBox(
            width: _MobileReceiveMetrics.qrWrapWidth,
            height: _MobileReceiveMetrics.qrPlateHeight,
          ),
    ],
  );
}

/// The plate's place while a hardware wallet still has to provide the
/// vault's address: dark glass in the code's shape, so the frame stays lit
/// around its prompt.
class _ReceiveSetupPlate extends StatelessWidget {
  const _ReceiveSetupPlate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: _MobileReceiveMetrics.qrWrapWidth,
      height: _MobileReceiveMetrics.qrPlateHeight,
      padding: const EdgeInsets.symmetric(
        horizontal: _MobileReceiveMetrics.qrPaddingX,
        vertical: _MobileReceiveMetrics.qrPaddingY,
      ),
      decoration: ShapeDecoration(
        color: colors.button.secondary.bg,
        shape: Neon.chamferBorder(
          cut: AppChamfer.large,
          side: BorderSide(color: colors.border.subtleOpacity),
        ),
      ),
      child: child,
    );
  }
}

/// The vault's address while a Keystone has not shared its public key.
class _KeystoneAddressSetup extends StatelessWidget {
  const _KeystoneAddressSetup();

  @override
  Widget build(BuildContext context) {
    final text = context.colors.text;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(AppIcons.keystone, size: 40, color: text.accent),
            const SizedBox(height: AppSpacing.md),
            Text(
              context.l10n.keystoneBonsaiAddressTitle,
              textAlign: TextAlign.center,
              style: AppTypography.bodyLarge.copyWith(
                color: text.accent,
                fontWeight: AppFontWeight.heading,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              context.l10n.keystoneBonsaiAddressBody,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(color: text.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Transparent's Legacy / Post-quantum choice, set into its code's frame
/// where Shielded has the renew control: a ring in the window colour opens
/// the frame's line around it.
class _TransparentKindSwitch extends StatelessWidget {
  const _TransparentKindSwitch({
    required this.selected,
    required this.onChanged,
  });

  final TransparentReceiveKind selected;
  final ValueChanged<TransparentReceiveKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final window = context.colors.background.window;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: window,
        shadows: [BoxShadow(color: window, blurRadius: 0, spreadRadius: 4)],
        shape: Neon.chamferBorder(),
      ),
      child: NeonSwitchTabs(
        key: const ValueKey('receive_transparent_kind_tabs'),
        labels: (
          context.l10n.receiveLegacy,
          context.l10n.receiveBonsaiTransparent,
        ),
        selected: selected.index,
        onChanged: (index) => onChanged(TransparentReceiveKind.values[index]),
        width: _MobileReceiveMetrics.kindSwitchWidth,
        height: _MobileReceiveMetrics.kindSwitchHeight,
        indicatorKey: const ValueKey('receive_transparent_kind_indicator'),
        tabKeys: (
          const ValueKey('receive_transparent_kind_legacy'),
          const ValueKey('receive_transparent_kind_quantum_safe'),
        ),
      ),
    );
  }
}

class _ReceiveAddressSummary extends StatelessWidget {
  const _ReceiveAddressSummary({
    required this.accountName,
    required this.type,
    required this.address,
    required this.quantumSafe,
    required this.reserveNote,
    required this.onShowHelp,
    this.adaptive = false,
  });

  final String accountName;
  final ReceiveAddressType type;

  /// The selected receiver's address. Empty while it loads or while it is
  /// unavailable, which the code's plate says.
  final String address;

  /// The selected receiver is the post-quantum vault's.
  final bool quantumSafe;

  /// Keeps room for the vault's note under every receiver, so a switch
  /// between them never moves the actions.
  final bool reserveNote;
  final VoidCallback onShowHelp;
  final bool adaptive;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    return SizedBox(
      key: const ValueKey('mobile_receive_address_summary'),
      width: _MobileReceiveMetrics.addressWidth,
      // Minimum heights, so larger text grows the summary instead of
      // clipping the account name.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: adaptive ? 0 : _MobileReceiveMetrics.addressHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: adaptive
                    ? 0
                    : _MobileReceiveMetrics.accountNameHeight,
              ),
              child: _ReceiveAccountCaption(name: accountName),
            ),
            const SizedBox(height: AppSpacing.xxs),
            if (address.isEmpty)
              const SizedBox(height: _MobileReceiveMetrics.addressLineHeight)
            else
              ReceiveAddressLine(
                key: ValueKey('mobile_receive_address_line_${type.name}'),
                type: type,
                address: address,
                height: _MobileReceiveMetrics.addressLineHeight,
                helpButtonSize: _MobileReceiveMetrics.addressLineHeight,
                helpIconSize: 20,
                helpIconColor: colors.icon.muted,
                helpGap: 10,
                scaleToFit: true,
                onShowHelp: onShowHelp,
              ),
            if (reserveNote)
              ExcludeSemantics(
                excluding: !quantumSafe,
                child: AnimatedOpacity(
                  opacity: quantumSafe ? 1 : 0,
                  // Fades in with the vault's address but leaves at once, so
                  // a newly chosen Legacy address never carries the note.
                  duration:
                      quantumSafe && !MediaQuery.disableAnimationsOf(context)
                      ? _MobileReceiveMotion.noteFade
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      // Keep the hyphenated term together; read as written.
                      l10n.receiveQuantumSafeLanding.replaceAll('-', '-\u2060'),
                      semanticsLabel: l10n.receiveQuantumSafeLanding,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(
                        color: colors.text.secondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Under a vault address that failed to load: its details and Retry.
class _ReceiveQuantumRetry extends StatelessWidget {
  const _ReceiveQuantumRetry({required this.details, required this.onRetry});

  final String details;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ...untranslatedDetailsButton(details),
      AppButton(
        variant: AppButtonVariant.ghost,
        onPressed: onRetry,
        child: Text(context.l10n.commonRetry),
      ),
    ],
  );
}

/// The account whose address this is, as the address line's red HUD caption
/// between two hairlines that light up toward it.
class _ReceiveAccountCaption extends StatelessWidget {
  const _ReceiveAccountCaption({required this.name});

  final String name;

  /// Leaves each hairline at least a short run beside a long name.
  static const _maxNameWidth = 200.0;
  static const _minRuleWidth = AppSpacing.sm;

  @override
  Widget build(BuildContext context) {
    final glow = context.colors.neon.glow;
    Widget rule({required bool towardRight}) {
      final lit = glow.withValues(alpha: 0.45);
      final dark = glow.withValues(alpha: 0);
      return Expanded(
        child: Container(
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: towardRight ? [dark, lit] : [lit, dark],
            ),
          ),
        ),
      );
    }

    // A narrow column (the wide layout's details, large text) shortens the
    // name rather than the hairlines.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          rule(towardRight: true),
          const SizedBox(width: AppSpacing.s),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(
                0.0,
                math.min(
                  _maxNameWidth,
                  constraints.maxWidth - 2 * (AppSpacing.s + _minRuleWidth),
                ),
              ),
            ),
            child: Text(
              name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: kNeonHudCaptionStyle.copyWith(
                color: glow,
                shadows: Neon.textGlow(glow, intensity: 0.35),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          rule(towardRight: false),
        ],
      ),
    );
  }
}

/// Request, under the copy row: a ghost button, its glyph lit red.
class _RequestTextButton extends StatelessWidget {
  const _RequestTextButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      enabled: enabled,
      child: SizedBox(
        width: _MobileReceiveMetrics.buttonStackWidth,
        height: _MobileReceiveMetrics.buttonHeight,
        child: AppButton(
          variant: AppButtonVariant.ghost,
          expand: true,
          constrainContent: true,
          height: _MobileReceiveMetrics.buttonHeight,
          iconGap: AppSpacing.xs,
          enabledLabelColor: colors.text.accent,
          pressedLabelColor: colors.text.accent,
          disabledBackgroundColor: const Color(0x00000000),
          onPressed: enabled ? onTap : null,
          leading: AppIcon(
            AppIcons.qr,
            size: _MobileReceiveMetrics.buttonIconSize,
            color: enabled ? colors.neon.glow : colors.text.disabled,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.labelMedium,
          ),
        ),
      ),
    );
  }
}
