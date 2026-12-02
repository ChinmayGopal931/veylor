import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zcash_wallet/src/core/formatting/zec_amount.dart';
import 'package:zcash_wallet/src/features/private_usd/models/private_usd_record_key.dart';
import 'package:zcash_wallet/src/features/private_usd/models/railgun_models.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_available_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_balance_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_convert_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_engine_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_relayer_claims_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/providers/private_usd_reverse_convert_provider.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_balance_repository.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_engine.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_reverse_funding.dart';
import 'package:zcash_wallet/src/features/private_usd/services/private_usd_swap_backend.dart';
import 'package:zcash_wallet/src/providers/account_provider.dart';
import 'package:zcash_wallet/src/providers/network_upgrade_window_provider.dart';
import 'package:zcash_wallet/src/rust/api/private_usd.dart';
import 'package:zcash_wallet/src/rust/frb_generated.dart';
import 'package:zcash_wallet/widgetbook/private_usd_use_cases.dart'
    show previewPrivateUsdAddress;

import 'support/fake_private_usd_backend.dart';
import '../../support/test_l10n.dart';

// The forward convert flow (plan reference §9.4 S3): zapp's
// `PrivateUsdConvertVMTest` button-enable cases, plus vizor's back and
// expiry rules (the review is its own route here). Time is the widget
// tester's fake clock; each quote is a real search over a scripted maker.
void main() {
  const account = 'account-1';
  const oneZec = 100000000;
  const zatPerUnit = 3;
  const feeZat = 10000;
  const validity = Duration(seconds: 300);
  const typing = PrivateUsdConvertTiming.typingDebounce;

  late FakePrivateUsdBackend backend;
  late PrivateUsdEngine engine;
  late ProviderContainer container;
  late List<int> asked;
  Completer<void>? quoteGate;
  late int? nextFee;
  var allowed = true;
  var upgradeWindow = NetworkUpgradeWindowState.none;
  late _UnavailableReversePage reversePage;
  late MemoryRelayerClaimsStore relayerClaims;

  PrivateUsdConvertNotifier notifier() =>
      container.read(privateUsdConvertProvider.notifier);
  PrivateUsdConvertState state() => container.read(privateUsdConvertProvider);

  void setHoldings(PrivateUsdZecHoldings holdings) =>
      container.read(_holdingsSource.notifier).set(holdings);

  var supportsPublic = true;
  Future<void> start(
    WidgetTester tester, {
    PrivateUsdZecHoldings holdings = const PrivateUsdZecHoldings(
      spendable: null,
    ),
    bool pageStarts = false,
    String? walletAddress,
    int reverseAvailable = 10000000,
  }) async {
    asked = [];
    _reverseAvailable = BigInt.from(reverseAvailable);
    nextFee = feeZat;
    quoteGate = null;
    allowed = true;
    upgradeWindow = NetworkUpgradeWindowState.none;
    reversePage = pageStarts
        ? _StartedReversePage()
        : _UnavailableReversePage();
    relayerClaims = MemoryRelayerClaimsStore();
    DateTime now() => tester.binding.clock.now();
    supportsPublic = true;
    backend = FakePrivateUsdBackend(records: {account: []})
      ..onQuote = (units) {
        if (!supportsPublic &&
            backend.quotedRecipients.last?.startsWith('0x') == true) {
          throw const ApiPrivateUsdError(
            code: ApiPrivateUsdErrorCode.publicPayoutUnavailable,
            message: 'not offered',
          );
        }
        asked.add(units);
        final depositZat = BigInt.from(units * zatPerUnit);
        final fee = nextFee == null ? null : BigInt.from(nextFee!);
        return ApiForwardQuote(
          publicPayoutAvailable: supportsPublic,
          recipient: backend.quotedRecipients.last == walletAddress
              ? null
              : backend.quotedRecipients.last,
          walletAddress: backend.quotedRecipients.last == walletAddress
              ? walletAddress
              : null,
          index: asked.length,
          expiresAt: now().add(validity).millisecondsSinceEpoch ~/ 1000,
          amount: '$units',
          relayerFee: '460000',
          receives: '${units * 97 ~/ 100}',
          depositZat: depositZat,
          depositFeeZat: fee,
          maxTotalZat: fee == null ? null : depositZat + fee,
        );
      };
    engine = PrivateUsdEngine(
      backend: _GatedBackend(backend, () => quoteGate),
      readMnemonic: (_) async => Uint8List.fromList(List.filled(32, 1)),
      allowed: () => allowed,
      now: now,
    );
    container = ProviderContainer(
      overrides: [
        accountProvider.overrideWith(_OneAccount.new),
        networkUpgradeWindowProvider.overrideWith((_) => upgradeWindow),
        privateUsdEngineProvider.overrideWithValue(engine),
        privateUsdCurrentDeploymentProvider.overrideWithValue(_sepolia),
        privateUsdReversePageProvider.overrideWithValue(reversePage),
        privateUsdRelayerClaimsStoreProvider.overrideWithValue(relayerClaims),
        privateUsdSwapBackendProvider.overrideWithValue(backend),
        privateUsdBalanceProvider(
          account,
        ).overrideWith(() => _EmptyBalance(account)),
        privateUsdReverseConvertProvider.overrideWith(_FundedReverse.new),
        privateUsdConvertClockProvider.overrideWithValue(now),
        _holdingsSource.overrideWith(() => _HoldingsNotifier(holdings)),
        privateUsdZecHoldingsProvider.overrideWith(
          (ref, _) => ref.watch(_holdingsSource),
        ),
      ],
    );
    await container.read(accountProvider.future);
    container.listen(privateUsdConvertProvider, (_, _) {});
  }

  Future<void> finish(WidgetTester tester) async {
    container.dispose();
    await engine.dispose();
    await tester.pump(Duration.zero);
  }

  void convertTest(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await finish(tester);
      }
    });
  }

  Future<void> type(WidgetTester tester, String amount) async {
    notifier().onAmountChanged(amount);
    await tester.pump(typing + const Duration(milliseconds: 1));
    await tester.pump(Duration.zero);
  }

  // Past the typing pause, and every step a quote awaits.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(typing + const Duration(milliseconds: 1));
    for (var i = 0; i < 10; i++) {
      await tester.pump(Duration.zero);
    }
  }

  PrivateUsdZecHoldings spendable(int zatoshi) => PrivateUsdZecHoldings(
    spendable: BigInt.from(zatoshi),
    authoritative: true,
  );

  const firstRecipient = '0x1111111111111111111111111111111111111111';
  const secondRecipient = '0x2222222222222222222222222222222222222222';

  for (final rejectOnAccept in [false, true]) {
    convertTest(
      'a recipient rejected at ${rejectOnAccept ? "accept" : "quote"} stays explained when the amount changes',
      (tester) async {
        const invalid = ApiPrivateUsdError(
          code: ApiPrivateUsdErrorCode.invalidDestination,
          message: 'invalid recipient',
        );
        await start(tester, holdings: spendable(oneZec));
        final original = backend.onQuote!;
        if (!rejectOnAccept) {
          backend.onQuote = (units) =>
              backend.quotedRecipients.last == firstRecipient
              ? throw invalid
              : original(units);
        }
        notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
        await type(tester, '0.5');
        if (rejectOnAccept) {
          expect(notifier().openReview(), isTrue);
          backend.acceptError = invalid;
          expect(await notifier().confirm(), isNull);
          expect(notifier().leaveReview(), isTrue);
        }
        final quotes = backend.quotedRecipients.length;
        await type(tester, '0.4');
        expect(
          state().message(testL10n),
          testL10n.privateUsdBridgeInvalidRecipient,
        );
        notifier().onMax();
        await settle(tester);
        expect(
          state().message(testL10n),
          testL10n.privateUsdBridgeInvalidRecipient,
        );
        expect(state().canReview, isFalse);
        expect(backend.quotedRecipients, hasLength(quotes));
        notifier().setDestination(PrivateUsdPayoutMode.public, secondRecipient);
        await settle(tester);
        expect(state().message(testL10n), isNull);
        expect(state().canReview, isTrue);
      },
    );
  }

  convertTest(
    'editing on review invalidates the old quote and only confirms the last recipient',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      notifier().setDestination(PrivateUsdPayoutMode.public, '0x123');
      expect(state().canConfirm, isFalse);
      expect(state().canRefreshQuote, isFalse);
      expect(state().quote, isNull);
      expect(await notifier().confirm(), isNull);

      final reviewedUnits = asked.last;
      final previousCount = asked.length;
      final pending = Completer<void>();
      quoteGate = pending;
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await settle(tester);
      notifier().setDestination(PrivateUsdPayoutMode.public, secondRecipient);
      pending.complete();
      quoteGate = null;
      await tester.pump(Duration.zero);
      expect(state().canConfirm, isFalse);
      await settle(tester);
      expect(asked.skip(previousCount), everyElement(reviewedUnits));
      expect(
        backend.quotedRecipients.where((to) => to == secondRecipient),
        hasLength(1),
      );
      expect(state().quote!.quote.recipient, secondRecipient);
      expect(state().canConfirm, isTrue);
      expect(await notifier().confirm(), isNotNull);
      expect(backend.acceptedRecipients, [secondRecipient]);
    },
  );

  convertTest(
    'equivalent address text preserves the reviewed index and an invalid checksum clears it',
    (tester) async {
      const address = '0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed';
      await start(tester, holdings: spendable(oneZec));
      notifier().setDestination(PrivateUsdPayoutMode.public, address);
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      final reviewed = state().quote;
      final count = asked.length;
      for (final edit in [' $address ', address.toLowerCase()]) {
        notifier().setDestination(PrivateUsdPayoutMode.public, edit);
        await settle(tester);
        expect(state().quote, same(reviewed));
        expect(state().canConfirm, isTrue);
      }
      notifier().setDestination(
        PrivateUsdPayoutMode.public,
        address.replaceFirst('A', 'a'),
      );
      await settle(tester);
      expect(state().canConfirm, isFalse);
      expect(state().quote, isNull);
      expect(asked, hasLength(count));
    },
  );

  convertTest(
    'a failed replacement quote can be retried on review for the same recipient',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      final original = backend.onQuote;
      backend.onQuote = (_) => throw const ApiPrivateUsdError(
        code: ApiPrivateUsdErrorCode.relayerUnreachable,
        message: 'relayer unavailable',
      );
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await settle(tester);
      expect(state().quote, isNull);
      expect(state().canRefreshQuote, isTrue);
      expect(state().canConfirm, isFalse);

      backend.onQuote = original;
      notifier().refreshQuote();
      await settle(tester);
      expect(state().quote!.quote.recipient, firstRecipient);
      expect(state().canConfirm, isTrue);
    },
  );

  convertTest(
    'a pasted shielded address recognized by Rust returns to My wallet',
    (tester) async {
      RustLib.initMock(api: _WalletAddressRust());
      addTearDown(RustLib.dispose);
      await start(
        tester,
        holdings: spendable(oneZec),
        walletAddress: previewPrivateUsdAddress,
      );
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      notifier().setDestination(
        PrivateUsdPayoutMode.shielded,
        previewPrivateUsdAddress.toUpperCase(),
      );
      await settle(tester);
      expect(backend.quotedRecipients.last, previewPrivateUsdAddress);
      expect(state().toWallet, isTrue);
      expect(state().canConfirm, isTrue);
      expect(state().quote!.quote.walletAddress, previewPrivateUsdAddress);
      expect(await notifier().confirm(), isNotNull);
      expect(backend.acceptedRecipients, [null]);
    },
  );

  convertTest(
    'public payouts unavailable blocks review and switching to my wallet requotes',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      supportsPublic = false;
      await type(tester, '0.5');
      final count = asked.length;
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await settle(tester);
      expect(asked, hasLength(count));
      expect(state().canReview, isFalse);
      expect(
        state().message(testL10n),
        testL10n.privateUsdBridgePublicUnavailable,
      );
      supportsPublic = true;
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await settle(tester);
      expect(asked, hasLength(count + 1));
      expect(state().canReview, isTrue);
      expect(state().quote!.quote.recipient, firstRecipient);
      notifier().setDestination(PrivateUsdPayoutMode.wallet, '');
      await settle(tester);
      expect(state().canReview, isTrue);
      expect(state().quote!.quote.recipient, isNull);
    },
  );

  convertTest(
    'a temporary USDC payout restriction keeps the address and allows a retry',
    (tester) async {
      const blocked = ApiPrivateUsdError(
        code: ApiPrivateUsdErrorCode.publicPayoutBlocked,
        message: 'USDC transfers are paused',
      );
      await start(tester, holdings: spendable(oneZec));
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      backend.acceptError = blocked;
      expect(await notifier().confirm(), isNull);
      expect(state().recipient, firstRecipient);
      expect(state().canConfirm, isFalse);
      expect(state().canRefreshQuote, isTrue);

      final original = backend.onQuote;
      backend.onQuote = (_) => throw blocked;
      notifier().refreshQuote();
      await settle(tester);
      expect(state().recipient, firstRecipient);
      expect(
        state().reviewMessage(testL10n),
        testL10n.privateUsdBridgePublicFailed,
      );
      expect(state().canRefreshQuote, isTrue);

      backend.onQuote = original;
      backend.acceptError = null;
      notifier().refreshQuote();
      await settle(tester);
      expect(await notifier().confirm(), isNotNull);
      expect(backend.acceptedRecipients.last, firstRecipient);
    },
  );

  convertTest(
    'live terms can withdraw a reviewed public payout before acceptance',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      backend.acceptError = const ApiPrivateUsdError(
        code: ApiPrivateUsdErrorCode.publicPayoutUnavailable,
        message: 'not offered',
      );
      expect(await notifier().confirm(), isNull);
      expect(state().publicPayoutAvailable, isFalse);
      expect(state().canConfirm, isFalse);
      expect(state().canRefreshQuote, isTrue);
      expect(state().quote, isNull);
      expect(state().isExpired, isFalse);
      expect(
        state().reviewMessage(testL10n),
        testL10n.privateUsdBridgePublicUnavailable,
      );
      backend.acceptError = null;
      notifier().refreshQuote();
      await settle(tester);
      expect(state().publicPayoutAvailable, isTrue);
      expect(state().canConfirm, isTrue);
    },
  );

  for (final (code, expected) in [
    (
      ApiPrivateUsdErrorCode.relayerFee,
      testL10n.privateUsdBridgeFeeLimit('2', 'tUSD'),
    ),
    (
      ApiPrivateUsdErrorCode.payoutBelowFee,
      testL10n.privateUsdConvertErrorBelowFee,
    ),
  ]) {
    convertTest('acceptance reports the live payout fee failure ($code)', (
      tester,
    ) async {
      await start(tester, holdings: spendable(oneZec));
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);
      backend.acceptError = ApiPrivateUsdError(code: code, message: 'live fee');
      expect(await notifier().confirm(), isNull);
      expect(state().reviewMessage(testL10n), expected);
    });
  }

  convertTest('a paused quote waits, then quotes the latest amount once', (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));
    allowed = false;
    await type(tester, '0.5');
    await tester.pump(const Duration(seconds: 3));
    expect(asked, isEmpty);
    expect(state().quoting, isTrue);

    await type(tester, '0.4');
    allowed = true;
    await tester.pump(PrivateUsdConvertTiming.tick);
    await tester.pump(Duration.zero);
    expect(state().canReview, isTrue);
    expect(state().quote!.totalZat, lessThanOrEqualTo(BigInt.from(40000000)));
    final count = asked.length;
    await tester.pump(const Duration(seconds: 3));
    expect(asked, hasLength(count));
  });

  convertTest('clearing a paused amount cancels its quote', (tester) async {
    await start(tester, holdings: spendable(oneZec));
    allowed = false;
    await type(tester, '0.5');
    await type(tester, '');
    allowed = true;
    await tester.pump(const Duration(seconds: 3));
    expect(asked, isEmpty);
    expect(state().quoting, isFalse);
  });

  convertTest('a paused reverse quote opens no page until resumed, and a '
      'failed page is not retried automatically', (tester) async {
    await start(tester);
    container.listen(privateUsdReverseConvertProvider, (_, _) {});
    final reverse = container.read(privateUsdReverseConvertProvider.notifier);
    allowed = false;
    reverse.onAmountChanged('1');
    await tester.pump(const Duration(seconds: 3));
    expect(reversePage.feeRequests, 0);
    expect(backend.secretsSeen, isEmpty);

    allowed = true;
    await tester.pump(PrivateUsdConvertTiming.tick);
    await tester.pump(Duration.zero);
    expect(reversePage.feeRequests, 1);
    expect(container.read(privateUsdReverseConvertProvider).quoting, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(reversePage.feeRequests, 1);
    expect(backend.secretsSeen, isEmpty);
  });

  convertTest('Max on a conversion to ZEC is the whole balance, which the '
      'quote splits into the escrow and both fees', (tester) async {
    await start(tester);
    container.listen(privateUsdReverseConvertProvider, (_, _) {});
    container.read(privateUsdReverseConvertProvider.notifier).onMax();
    expect(container.read(privateUsdReverseConvertProvider).amountText, '10');
  });

  // The maker quotes 5 to 50 tUSD of escrow: the totals one bridge may debit
  // are worked out from the range, once Rust refuses a total outside them.
  convertTest('a conversion to ZEC outside one bridge names the least or the '
      'most to enter', (tester) async {
    await start(tester, pageStarts: true, reverseAvailable: 100000000);
    container.listen(privateUsdReverseConvertProvider, (_, _) {});
    backend
      ..reverseRangeAnswer = const ApiReverseRange(
        leastTotal: '5520000',
        mostTotal: '50630000',
      )
      ..onReverseQuote = (_) => throw const ApiPrivateUsdError(
        code: ApiPrivateUsdErrorCode.amountOutOfRange,
        message: 'range',
      );
    final reverse = container.read(privateUsdReverseConvertProvider.notifier);
    String? message() =>
        container.read(privateUsdReverseConvertProvider).message(testL10n);

    reverse.onAmountChanged('3');
    await settle(tester);
    expect(message(), testL10n.privateUsdReverseBelowSwapSizes('\$5.52'));

    reverse.onAmountChanged('60');
    await settle(tester);
    expect(message(), testL10n.privateUsdReverseAboveSwapSizes('\$50.63'));
    expect(backend.reverseTotals, [3000000, 60000000]);
  });

  convertTest('Max on a conversion to ZEC asks for no more than one bridge '
      'takes', (tester) async {
    await start(tester, pageStarts: true, reverseAvailable: 100000000);
    container.listen(privateUsdReverseConvertProvider, (_, _) {});
    backend
      ..reverseRangeAnswer = const ApiReverseRange(
        leastTotal: '5520000',
        mostTotal: '50630000',
      )
      ..onReverseQuote = (_) => throw const ApiPrivateUsdError(
        code: ApiPrivateUsdErrorCode.makerUnavailable,
        message: 'down',
      );

    container.read(privateUsdReverseConvertProvider.notifier).onMax();
    expect(container.read(privateUsdReverseConvertProvider).amountText, '100');
    await settle(tester);

    expect(backend.reverseTotals, [50630000]);
  });

  convertTest('clearing a paused reverse amount cancels the pending page '
      'and quote', (tester) async {
    await start(tester);
    container.listen(privateUsdReverseConvertProvider, (_, _) {});
    final reverse = container.read(privateUsdReverseConvertProvider.notifier);
    allowed = false;
    reverse.onAmountChanged('1');
    await tester.pump(const Duration(seconds: 3));
    reverse.onAmountChanged('');
    allowed = true;
    await tester.pump(const Duration(seconds: 3));
    expect(reversePage.feeRequests, 0);
    expect(backend.secretsSeen, isEmpty);
    expect(container.read(privateUsdReverseConvertProvider).quoting, isFalse);
  });

  convertTest(
    'a typed amount is quoted once its price is known, and reviewed as it '
    'costs in all',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));

      await type(tester, '0.5');

      final quote = state().quote!;
      expect(quote.totalZat, BigInt.from(49999999));
      expect(quote.feeZat, BigInt.from(feeZat));
      expect(state().canReview, isTrue);
      expect(asked.where((u) => u == _sepolia.minSwapUnits), hasLength(1));
      expect(asked, hasLength(2));

      await type(tester, '0.4');

      expect(asked, hasLength(3));
    },
  );

  convertTest(
    'more than the wallet can spend is said at once, without asking for a '
    'quote',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));

      await type(tester, '2');

      expect(
        state().message(testL10n),
        testL10n.privateUsdConvertInsufficient(
          ZecAmount.fromZatoshi(BigInt.from(oneZec)).activity.toString(),
        ),
      );
      expect(state().isAmountInvalid, isTrue);
      expect(state().canReview, isFalse);
      expect(asked, isEmpty);
    },
  );

  convertTest("a zero still being typed isn't flagged or quoted", (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));

    for (final typed in ['0', '0.0']) {
      await type(tester, typed);
    }

    expect(state().isAmountInvalid, isFalse);
    expect(state().message(testL10n), isNull);
    expect(asked, isEmpty);
  });

  convertTest("the maximum can't change an amount once the review is up", (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));
    await type(tester, '0.5');
    quoteGate = Completer<void>();

    notifier().onMax();
    await tester.pump(Duration.zero);
    expect(state().canReview, isFalse);
    expect(notifier().openReview(), isFalse);
    expect(state().step, PrivateUsdConvertStep.amount);
    quoteGate!.complete();
    await tester.pump(Duration.zero);
    await tester.pump(Duration.zero);

    expect(state().step, PrivateUsdConvertStep.amount);
    expect(parseZecAmount(state().amountText), BigInt.from(oneZec));
    expect(state().quote!.totalZat, BigInt.from(oneZec));
    expect(asked.last, 33330000);
  });

  convertTest(
    'the maximum fills in the whole balance at once, then what its quote '
    'pays for',
    (tester) async {
      await start(tester, holdings: spendable(oneZec + 2));
      quoteGate = Completer<void>();

      notifier().onMax();
      await tester.pump(Duration.zero);

      expect(state().amountText, '1.00000002');
      expect(state().quoting, isTrue);
      expect(state().canReview, isFalse);
      quoteGate!.complete();
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(parseZecAmount(state().amountText), BigInt.from(oneZec));
      expect(state().quoting, isFalse);
      expect(asked.last, 33330000);
    },
  );

  // The maker quotes 5 to 50 tUSD: an amount outside them spends no swap
  // index for an unsupported size. The boundary quote says what to enter.
  convertTest(
    'an amount short of the smallest swap names the least ZEC to enter and '
    'what that swap delivers',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));

      await type(tester, '0.01');

      expect(
        state().message(testL10n),
        testL10n.privateUsdConvertBelowSwapSizes(
          '0.1501 ZEC',
          '\$5.00',
          '\$4.85',
        ),
      );
      expect(state().canReview, isFalse);
      expect(asked, [_sepolia.minSwapUnits]);
    },
  );

  convertTest('typing the maximum and Use it all both review the largest '
      "swap at the wallet's fee for that swap", (tester) async {
    const maxFee = 25000;
    final total = _sepolia.maxSwapUnits * zatPerUnit + maxFee;
    await start(tester, holdings: spendable(total));
    final quote = backend.onQuote!;
    backend.onQuote = (units) {
      nextFee = units == _sepolia.maxSwapUnits ? maxFee : feeZat;
      return quote(units);
    };

    await type(tester, formatZecAmount(BigInt.from(total)));
    expect(state().canReview, isTrue);
    expect(state().message(testL10n), isNull);
    expect(state().quote!.requestedUnits, _sepolia.maxSwapUnits);
    notifier().onMax();
    await settle(tester);
    expect(state().canReview, isTrue);
    expect(state().quote!.totalZat, BigInt.from(total));
  });

  convertTest('Use it all distinguishes a deployment mismatch from a maker '
      'that cannot be reached', (tester) async {
    await start(tester, holdings: spendable(10 * oneZec));
    for (final (code, message) in [
      (
        ApiPrivateUsdErrorCode.wrongDeployment,
        testL10n.privateUsdConvertErrorDeployment,
      ),
      (
        ApiPrivateUsdErrorCode.makerUnavailable,
        testL10n.privateUsdConvertErrorMaker,
      ),
    ]) {
      backend.onQuote = (_) =>
          throw ApiPrivateUsdError(code: code, message: '');
      notifier().onMax();
      await settle(tester);
      expect(state().canReview, isFalse);
      expect(state().message(testL10n), message);
    }
  });

  convertTest('the maximum past the largest swap fills in what the largest '
      'costs', (tester) async {
    await start(tester, holdings: spendable(10 * oneZec));

    notifier().onMax();
    await tester.pump(Duration.zero);
    await tester.pump(Duration.zero);

    expect(state().quote!.requestedUnits, _sepolia.maxSwapUnits);
    expect(state().amountText, '1.5001');
    expect(state().canReview, isTrue);
    expect(asked, [_sepolia.minSwapUnits, _sepolia.maxSwapUnits]);
  });

  convertTest(
    'changing the recipient while Use it all loads still quotes and fills the largest swap',
    (tester) async {
      await start(tester, holdings: spendable(10 * oneZec));
      await type(tester, '0.5');
      final pending = Completer<void>();
      quoteGate = pending;
      notifier().onMax();
      await tester.pump(Duration.zero);
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      quoteGate = null;
      await settle(tester);
      expect(state().quote, isNull);
      expect(state().canReview, isFalse);
      // The engine runs one quote at a time for each account.
      pending.complete();
      await settle(tester);
      final replacement = state().quote!;
      expect(replacement.requestedUnits, _sepolia.maxSwapUnits);
      expect(replacement.quote.recipient, firstRecipient);
      expect(state().amountText, formatZecAmount(replacement.totalZat));
      expect(state().canReview, isTrue);
      expect(
        backend.quotedRecipients.where((to) => to == firstRecipient),
        hasLength(1),
      );
    },
  );

  convertTest(
    'a first price arriving during a destination edit sizes the new maximum without a second probe',
    (tester) async {
      await start(tester, holdings: spendable(10 * oneZec));
      final pending = Completer<void>();
      quoteGate = pending;
      notifier().onMax();
      await tester.pump(Duration.zero);
      notifier().setDestination(PrivateUsdPayoutMode.public, firstRecipient);
      quoteGate = null;
      pending.complete();
      await tester.pump(Duration.zero);
      expect(asked, [_sepolia.minSwapUnits]);
      expect(state().quote, isNull);
      await settle(tester);
      expect(asked, [_sepolia.minSwapUnits, _sepolia.maxSwapUnits]);
      expect(backend.quotedRecipients, [null, firstRecipient]);
      expect(state().quote!.quote.recipient, firstRecipient);
      expect(state().amountText, '1.5001');
      expect(state().canReview, isTrue);
    },
  );

  convertTest(
    "while the wallet syncs, the balance it hasn't caught up on is said, and "
    'the maximum waits for it',
    (tester) async {
      await start(
        tester,
        holdings: PrivateUsdZecHoldings(
          spendable: BigInt.from(oneZec),
          authoritative: true,
          catchingUp: true,
          syncPercent: 42,
        ),
      );

      expect(state().holdings.syncPercent, 42);
      expect(state().canMax, isFalse);

      setHoldings(spendable(oneZec));
      await tester.pump(Duration.zero);
      expect(state().holdings.catchingUp, isFalse);
      expect(state().canMax, isTrue);

      // Nor before the balance is Rust's own (the last completed sync's).
      setHoldings(PrivateUsdZecHoldings(spendable: BigInt.from(oneZec)));
      await tester.pump(Duration.zero);
      expect(state().canMax, isFalse);
    },
  );

  convertTest(
    "an offer the wallet can't price the fee of can't be reviewed, and says "
    'why',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      nextFee = null;

      await type(tester, '0.5');

      expect(state().quote, isNull);
      expect(
        state().message(testL10n),
        testL10n.privateUsdConvertErrorUnpayable,
      );
      expect(state().canReview, isFalse);
    },
  );

  convertTest('back from the review returns to the amount, but not while '
      'confirming', (tester) async {
    await start(tester, holdings: spendable(oneZec));
    await type(tester, '0.5');
    expect(notifier().openReview(), isTrue);
    expect(state().step, PrivateUsdConvertStep.review);

    expect(notifier().leaveReview(), isTrue);
    expect(state().step, PrivateUsdConvertStep.amount);

    expect(notifier().openReview(), isTrue);
    final accepting = Completer<void>();
    backend.onAccept = (index) =>
        ApiAcceptResult(kind: ApiAcceptKind.accepted, index: index);
    quoteGate = accepting;
    final confirmed = notifier().confirm();
    await tester.pump(Duration.zero);
    expect(state().isConfirming, isTrue);
    expect(notifier().leaveReview(), isFalse);
    expect(state().isConfirming, isTrue);
    accepting.complete();
    await tester.pump(Duration.zero);
    expect(
      await confirmed,
      PrivateUsdRoutePath(
        direction: PrivateUsdDirection.forward,
        index: state().quote!.index,
      ),
    );
    // Relayer claims are on by default.
    expect(backend.acceptedRelayerClaims, [true]);
  });

  convertTest('a bridge takes the relayer-claims setting as it is', (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));
    relayerClaims.stored = false;
    await type(tester, '0.5');
    expect(notifier().openReview(), isTrue);
    expect(await notifier().confirm(), isNotNull);
    expect(backend.acceptedRelayerClaims, [false]);
  });

  convertTest('the upgrade hold opens no swap and keeps the quote', (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));
    await type(tester, '0.5');
    expect(notifier().openReview(), isTrue);
    upgradeWindow = const NetworkUpgradeWindowState(
      nextActivationHeight: 3543405,
      holdsTransactions: true,
    );
    expect(await notifier().confirm(), isNull);
    expect(
      state().startError?.call(testL10n),
      testL10n.privateUsdNetworkUpgradeHold,
    );
    expect(backend.acceptedRelayerClaims, isEmpty);
    expect(state().quoteSpent, isFalse);
  });

  convertTest('a relayer-claims setting that cannot be read starts nothing', (
    tester,
  ) async {
    await start(tester, holdings: spendable(oneZec));
    relayerClaims.failing = true;
    await type(tester, '0.5');
    expect(notifier().openReview(), isTrue);
    expect(await notifier().confirm(), isNull);
    expect(
      state().startError?.call(testL10n),
      testL10n.privateUsdConvertStartFailed,
    );
    expect(backend.acceptedRelayerClaims, isEmpty);
  });

  convertTest(
    'a quote stops being offered 20 s before it expires, and on the amount '
    'step it is replaced at its size',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      await type(tester, '0.5');
      final first = state().quote!;
      expect(state().canReview, isTrue);

      // Hold the replacement, to see the expired quote meanwhile.
      quoteGate = Completer<void>();
      await tester.pump(validity);
      expect(state().quote!.index, first.index);
      expect(state().isExpired, isTrue);
      expect(state().canReview, isFalse);
      expect(state().quoting, isTrue);

      quoteGate!.complete();
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(asked, hasLength(3));
      expect(asked.last, first.requestedUnits);
      expect(state().quote!.index, isNot(first.index));
      expect(state().canReview, isTrue);
    },
  );

  convertTest(
    "on the review an expired quote waits for 'Refresh quote', which keeps "
    'the review',
    (tester) async {
      await start(tester, holdings: spendable(oneZec));
      await type(tester, '0.5');
      expect(notifier().openReview(), isTrue);

      await tester.pump(validity);
      expect(state().isExpired, isTrue);
      expect(state().canConfirm, isFalse);
      expect(state().message(testL10n), testL10n.privateUsdConvertQuoteRanOut);
      expect(asked, hasLength(2));

      final requested = state().quote!.requestedUnits;
      notifier().refreshQuote();
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);

      expect(asked.last, requested);
      expect(state().step, PrivateUsdConvertStep.review);
      expect(state().isExpired, isFalse);
      expect(state().canConfirm, isTrue);
    },
  );
}

final _holdingsSource =
    NotifierProvider<_HoldingsNotifier, PrivateUsdZecHoldings>(
      () => _HoldingsNotifier(const PrivateUsdZecHoldings()),
    );

class _WalletAddressRust implements RustLibApi {
  @override
  bool crateApiPrivateUsdPrivateUsdIsValidRailgunAddress({
    required String address,
  }) => address == previewPrivateUsdAddress;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyBalance extends PrivateUsdBalanceNotifier {
  _EmptyBalance(super.accountUuid);

  @override
  PrivateUsdBalanceState build() => const PrivateUsdBalanceState();
}

const _dollars = '0x64c4a5cb09fe0b706d4cf24dc0a45fff275d727c';

/// Testnet's pins as the flows read them: the maker quotes 5 to 50 tUSD.
const _sepolia = ApiDeployment(
  network: 'testnet',
  railgunNetwork: 'sepolia',
  chainId: 11155111,
  token: _dollars,
  tokenDecimals: 6,
  keylessRpcUrl: 'https://ethereum-sepolia-rpc.publicnode.com',
  poiNodeUrl: 'https://ppoi.fdi.network/',
  railgunProxy: '0xeCFCf3b4eC647c4Ca6D49108b311b7a7C9543fea',
  relayAdapt: '0x7e3d929EbD5bDC84d02Bd3205c777578f33A214D',
  relayerRailgunAddress: '0zk1relayer',
  allowedHosts: ['ethereum-sepolia-rpc.publicnode.com'],
  rpcHosts: ['ethereum-sepolia-rpc.publicnode.com'],
  swapContract: '0x62ce626c5a30528b8ee33145d491785082a6cf8a',
  explorerTxPrefix: 'https://sepolia.etherscan.io/tx/',
  railscanTxPrefix: 'https://railscan.io/sepolia/tx/',
  zcashConfirmations: 2,
  escrowConfirmations: 2,
  screeningSeconds: 60,
  maxRelayerFee: '2000000',
  minSwapUnits: 5000000,
  maxSwapUnits: 50000000,
  usdTokens: [ApiUsdToken(address: _dollars, symbol: 'tUSD')],
  bridgeAvailable: true,
);

// What [_FundedReverse] holds; each test's `start` sets it.
var _reverseAvailable = BigInt.from(10000000);

class _FundedReverse extends PrivateUsdReverseConvertNotifier {
  @override
  PrivateUsdReverseConvertState build() =>
      super.build().copyWith(available: _reverseAvailable);
}

/// A page that loads Railgun's unshield fee.
class _StartedReversePage extends _UnavailableReversePage {
  @override
  Future<RailgunFees> fees(String accountUuid) async {
    feeRequests++;
    return const RailgunFees(unshieldBasisPoints: 25);
  }
}

class _UnavailableReversePage implements PrivateUsdReversePage {
  var feeRequests = 0;

  @override
  Future<RailgunFees> fees(String accountUuid) async {
    feeRequests++;
    throw StateError('page unavailable');
  }

  @override
  Future<String> address(String accountUuid) => throw UnimplementedError();

  @override
  Future<RailgunReverseCost> reverseCost(
    String accountUuid,
    RailgunReverseCostRequest request,
  ) => throw UnimplementedError();

  @override
  Future<RailgunReverseTransaction> prepareReverse(
    String accountUuid,
    RailgunReverseRequest request,
  ) => throw UnimplementedError();
}

class _HoldingsNotifier extends Notifier<PrivateUsdZecHoldings> {
  _HoldingsNotifier(this.initial);

  final PrivateUsdZecHoldings initial;

  @override
  PrivateUsdZecHoldings build() => initial;

  void set(PrivateUsdZecHoldings next) => state = next;
}

class _OneAccount extends AccountNotifier {
  @override
  FutureOr<AccountState> build() => const AccountState(
    accounts: [
      AccountInfo(
        uuid: 'account-1',
        name: 'Main',
        order: 0,
        zip32AccountIndex: 0,
      ),
    ],
    activeAccountUuid: 'account-1',
  );
}

/// Holds quotes and accepts while [gate] is set.
class _GatedBackend extends FakePrivateUsdBackend {
  _GatedBackend(this.inner, this.gate) : super(records: inner.records);

  final FakePrivateUsdBackend inner;
  final Completer<void>? Function() gate;

  @override
  Future<ApiReverseQuote> reverseQuote(
    String accountUuid,
    PrivateUsdSecretReader secret, {
    required int total,
    required int unshieldBasisPoints,
  }) => inner.reverseQuote(
    accountUuid,
    secret,
    total: total,
    unshieldBasisPoints: unshieldBasisPoints,
  );

  @override
  Future<ApiReverseRange> reverseRange({required int unshieldBasisPoints}) =>
      inner.reverseRange(unshieldBasisPoints: unshieldBasisPoints);

  @override
  Future<ApiForwardQuote> forwardQuote(
    String accountUuid,
    PrivateUsdSecretReader secret, {
    required int units,
    String? recipient,
  }) async {
    final hold = gate();
    if (hold != null) await hold.future;
    return inner.forwardQuote(
      accountUuid,
      secret,
      units: units,
      recipient: recipient,
    );
  }

  @override
  Future<ApiAcceptResult> forwardAccept(
    String accountUuid,
    PrivateUsdSecretReader secret, {
    required int opId,
    required int index,
    required BigInt maxTotalZat,
    required bool relayerClaims,
    String? recipient,
  }) async {
    final hold = gate();
    if (hold != null) await hold.future;
    return inner.forwardAccept(
      accountUuid,
      secret,
      opId: opId,
      index: index,
      maxTotalZat: maxTotalZat,
      relayerClaims: relayerClaims,
      recipient: recipient,
    );
  }
}
