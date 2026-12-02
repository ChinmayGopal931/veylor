import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zcash_wallet/src/core/formatting/address_display.dart';
import 'package:zcash_wallet/src/core/l10n/app_language.dart';
import 'package:zcash_wallet/src/core/layout/app_form_factor.dart';
import 'package:zcash_wallet/src/core/theme/app_theme.dart';
import 'package:zcash_wallet/src/core/widgets/app_button.dart';
import 'package:zcash_wallet/src/core/widgets/full_address_viewer.dart';
import 'package:zcash_wallet/src/features/address_scan/widgets/address_qr_scan_modal.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_convert_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/widgets/mobile/private_usd_convert_widgets.dart';
import 'package:zcash_wallet/src/features/private_usd/widgets/private_usd_bridge_destination.dart';
import 'package:zcash_wallet/src/features/swap/domain/swap_asset.dart';
import 'package:zcash_wallet/src/features/swap/widgets/swap_asset_icon.dart';
import 'package:zcash_wallet/widgetbook/private_usd_use_cases.dart';

import '../../support/address_scan_camera.dart';
import '../../support/app_test_fonts.dart';
import '../../support/test_l10n.dart';

void main() {
  setUpAll(loadAppTestFonts);
  const recipient = '0x1111111111111111111111111111111111111111';
  Finder key(String name) => find.byKey(ValueKey('private_usd_bridge_$name'));

  Future<void> card(
    WidgetTester tester,
    PrivateUsdConvertState state,
    void Function(PrivateUsdPayoutMode, String) apply,
  ) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      home: AppTheme(
        data: AppThemeData.dark,
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 340,
              child: PrivateUsdEstimatePanel(
                caption: const PrivateUsdPanelCaption.privateUsd(),
                estimate: r'$15.50',
                quoting: false,
                destination: PrivateUsdBridgeDestination(
                  state: state,
                  chainId: 11155111,
                  tokenSymbol: 'tUSD',
                  isRailgunAddress: previewPrivateUsdIsRailgunAddress,
                  onChanged: apply,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'the receive card keeps the address field in its editor and can show a complete shielded address',
    (tester) async {
      final events = <String>[];
      await card(
        tester,
        previewPrivateUsdConvertState(quote: previewPrivateUsdQuote()),
        (_, to) => events.add(to),
      );
      expect(key('recipient'), findsNothing);
      expect(
        tester.getCenter(key('destination')).dx,
        greaterThan(
          tester
              .getCenter(find.text(testL10n.privateUsdTitle.toUpperCase()))
              .dx,
        ),
      );
      await tester.tap(key('destination'));
      await tester.pumpAndSettle();
      await tester.tap(key('verify'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FullAddressText>(find.byType(FullAddressText)).address,
        previewPrivateUsdAddress,
      );
      final field = find.descendant(
        of: key('recipient'),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, previewPrivateUsdRecipient);
      await tester.pump();
      await tester.tap(key('verify'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FullAddressText>(find.byType(FullAddressText)).address,
        previewPrivateUsdRecipient,
      );
      expect(events, isEmpty);
      await tester.tap(key('apply'));
      await tester.pumpAndSettle();
      expect(events, [previewPrivateUsdRecipient]);
      expect(key('recipient'), findsNothing);
    },
  );

  testWidgets(
    'desktop Pay scanner populates a draft and cancel keeps the reviewed recipient',
    (tester) async {
      mockAddressScanCamera();
      final applied = <String>[];
      await card(
        tester,
        previewPrivateUsdConvertState(
          quote: previewPrivateUsdQuote(recipient: recipient),
          payoutMode: PrivateUsdPayoutMode.public,
        ),
        (_, to) => applied.add(to),
      );
      expect(find.text(truncatedAddress(recipient)), findsOneWidget);
      await tester.tap(key('destination'));
      await tester.pumpAndSettle();
      await tester.tap(key('scan'));
      await tester.pumpAndSettle();
      final scanner = tester.widget<AddressQrScanModal>(
        find.byType(AddressQrScanModal),
      );
      final result = await scanner.resolve(
        'ethereum:$previewPrivateUsdEthereumAddress@11155111',
      );
      expect(result.address, previewPrivateUsdEthereumAddress);
      scanner.onAddressScanned(result.address!);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: key('recipient'),
          matching: find.text(previewPrivateUsdEthereumAddress),
        ),
        findsOneWidget,
      );
      expect(applied, isEmpty);
      Navigator.pop(tester.element(key('recipient')));
      await tester.pumpAndSettle();
      expect(applied, isEmpty);
      expect(find.text(truncatedAddress(recipient)), findsOneWidget);
    },
    skip: !kDesktopFormFactor,
  );

  testWidgets('unavailable public payouts offer a way back to My wallet', (
    tester,
  ) async {
    final applied = <PrivateUsdPayoutMode>[];
    await card(
      tester,
      previewPrivateUsdConvertState(
        quote: previewPrivateUsdQuote(publicPayoutAvailable: false),
      ),
      (mode, _) => applied.add(mode),
    );
    await tester.tap(key('destination'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(testL10n.privateUsdBridgePublic));
    await tester.pumpAndSettle();
    final publicCoin = tester.widget<SwapAssetIcon>(
      find.byWidgetPredicate(
        (widget) => widget is SwapAssetIcon && widget.asset == SwapAsset.usdc,
      ),
    );
    expect(publicCoin.showChainBadge, isFalse);
    expect(
      find.text(testL10n.privateUsdBridgePublicUnavailableChoice('tUSD')),
      findsOneWidget,
    );
    expect(key('recipient'), findsOneWidget);
    expect(tester.widget<AppButton>(key('apply')).onPressed, isNull);
    await tester.enterText(
      find.descendant(
        of: key('recipient'),
        matching: find.byType(EditableText),
      ),
      recipient,
    );
    await tester.pump();
    expect(tester.widget<AppButton>(key('apply')).onPressed, isNotNull);
    expect(find.text(testL10n.commonTryAgain), findsOneWidget);
    await tester.tap(key('own'));
    await tester.pumpAndSettle();
    expect(applied, [PrivateUsdPayoutMode.wallet]);
  });
}
