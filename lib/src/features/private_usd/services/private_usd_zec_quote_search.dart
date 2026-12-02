import '../../../rust/api/private_usd.dart' as rust;
import '../models/private_usd_fees.dart';

/// An offer the wallet can pay now: the maker's quote for [requestedUnits],
/// its deposit, the maker's open fee where it asks one, and the network fees
/// on them.
class PrivateUsdZecQuote {
  const PrivateUsdZecQuote({required this.quote, required this.requestedUnits});

  final rust.ApiForwardQuote quote;

  /// What was asked for, in USDC base units: asked for again first when
  /// this quote runs out.
  final int requestedUnits;

  int get index => quote.index;
  BigInt get depositZat => quote.depositZat;

  /// The maker asks a fee before it opens the swap, paid apart from the
  /// deposit and never refunded.
  bool get asksOpenFee => quote.openFeeZat != null;

  /// That fee; zero where the maker asks none.
  BigInt get openFeeZat => quote.openFeeZat ?? BigInt.zero;

  /// The Zcash network fees: the deposit's, and the open fee payment's.
  BigInt get feeZat =>
      quote.depositFeeZat! + (quote.openFeeNetworkZat ?? BigInt.zero);

  /// What it costs in all: the deposit, the open fee and their network fees.
  BigInt get totalZat => depositZat + feeZat + openFeeZat;

  /// The most the deposit may cost, as accept takes it.
  BigInt get maxTotalZat => quote.maxTotalZat!;

  /// The dollars that arrive, in USDC base units (never a `double`).
  BigInt get receives => BigInt.parse(quote.receives);
  BigInt get relayerFee => BigInt.parse(quote.relayerFee);
  BigInt? get networkCost => switch (quote.networkCost) {
    final cost? => BigInt.parse(cost),
    null => null,
  };

  DateTime get expiresAt =>
      DateTime.fromMillisecondsSinceEpoch(quote.expiresAt * 1000);

  /// Where it asks an open fee, when Rust stops paying it: the least life
  /// the fee needs to be mined in time before [expiresAt].
  DateTime? get openFeePayBy => switch (quote.openFeePayBy) {
    final payBy? => DateTime.fromMillisecondsSinceEpoch(payBy * 1000),
    null => null,
  };
}

/// No quote fits the entered ZEC: still too dear after every refinement.
class PrivateUsdNoQuoteFitsException implements Exception {
  const PrivateUsdNoQuoteFitsException();

  @override
  String toString() => 'No quote fits the entered ZEC amount.'; // l10n-ignore: exception text
}

/// The entered ZEC buys a swap size the maker does not quote: less than its
/// smallest ([tooLittle]), or more than its largest. [units] is that edge,
/// and [receives] and [zat] come from that edge's own quote: what a swap of
/// it delivers, and the least ZEC that buys the smallest or the most that
/// buys no more than the largest.
class PrivateUsdZecOutOfRangeException implements Exception {
  const PrivateUsdZecOutOfRangeException({
    required this.tooLittle,
    required this.units,
    required this.zat,
    required this.receives,
  });

  final bool tooLittle;
  final int units;
  final BigInt zat;
  final BigInt receives;

  @override
  String toString() => 'The entered ZEC is outside the swap sizes.'; // l10n-ignore: exception text
}

/// Finds the dearest quote whose deposit and network fee fit a ZEC total,
/// within the swap sizes the maker quotes, [minUnits] to [maxUnits].
///
/// Every quote spends a swap index, so the latest quote prices the next
/// while it holds, and an amount usually takes one: a search makes at most
/// a price probe of the smallest swap and [maxQuotes] quotes, and none for a
/// size the maker would refuse. Amounts are integers throughout: zatoshi
/// and USDC base units, never a `double`.
class PrivateUsdZecQuoteSearch {
  PrivateUsdZecQuoteSearch(
    this._quote, {
    required this.minUnits,
    required this.maxUnits,
    int Function()? nowSeconds,
    BigInt Function()? leastFeeZat,
    rust.ApiForwardQuote? latestPrice,
  }) : _latest = latestPrice,
       _nowSeconds =
           nowSeconds ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
       _leastFeeZat = leastFeeZat ?? (() => kPrivateUsdPreNu7LeastFeeZat);

  final Future<rust.ApiForwardQuote> Function(int units) _quote;
  final int Function() _nowSeconds;

  /// ZIP 317's least fee, assumed while a quote's own fee is not known.
  final BigInt Function() _leastFeeZat;
  rust.ApiForwardQuote? _latest;

  /// May price a new destination. The new recipient always gets its own quote.
  rust.ApiForwardQuote? get latestPrice => _latest;

  /// The least and the most one swap may be, in USDC base units. A quote of
  /// the least prices the next while no quote holds: its network cost is
  /// the fixed part of every price, so the price comes out to the zatoshi.
  final int minUnits;
  final int maxUnits;

  static const maxQuotes = 3;

  /// The dearest quote within [totalZat]; [requestedUnits] goes first when
  /// a quote for it just ran out. With [most], a total that buys more than
  /// the largest swap is quoted for the largest. A maker's refusal is its
  /// own error.
  Future<PrivateUsdZecQuote> quote(
    BigInt totalZat, {
    int? requestedUnits,
    bool most = false,
  }) async {
    final latest = _latest;
    final needsProbe =
        requestedUnits == null &&
        (latest == null || latest.expiresAt <= _nowSeconds());
    final minimum = BigInt.from(minUnits);
    final maximum = BigInt.from(maxUnits);
    int bounded(BigInt estimate, int upper) {
      if (estimate <= minimum) return minUnits;
      if (estimate >= BigInt.from(upper)) return upper;
      return estimate.toInt();
    }

    var units = requestedUnits ?? minUnits;
    if (requestedUnits == null && !needsProbe) {
      units = bounded(_unitsFor(totalZat, latest!, _leastFeeZat()), maxUnits);
    }

    final limit = maxQuotes + (needsProbe ? 1 : 0);
    for (var attempt = 0; attempt < limit; attempt++) {
      final quote = await _quote(units);
      _latest = quote;
      final leastFee = _leastFeeZat();
      final estimate = _unitsFor(totalZat, quote, leastFee);

      // The wallet can need different notes (and fees) at each size.
      // Only the quote at the boundary can say what that boundary costs.
      if (units == minUnits) {
        final leastZat = quote.depositZat + _feesZat(quote, leastFee);
        if (totalZat < leastZat) {
          throw PrivateUsdZecOutOfRangeException(
            tooLittle: true,
            units: units,
            zat: leastZat,
            receives: BigInt.parse(quote.receives),
          );
        }
        if (attempt == 0 && requestedUnits == null && estimate > minimum) {
          units = bounded(estimate, maxUnits);
          continue;
        }
      }
      // A lower fee than the price probe's can put the largest swap in
      // reach. Leave one request to refine if its own fee is higher.
      if (requestedUnits == null &&
          units < maxUnits &&
          estimate >= maximum &&
          attempt + 2 < limit) {
        units = maxUnits;
        continue;
      }
      final payable = _payable(quote, units);
      if (units == maxUnits &&
          requestedUnits == null &&
          !most &&
          estimate > maximum) {
        throw PrivateUsdZecOutOfRangeException(
          tooLittle: false,
          units: units,
          zat: _zatFor(maxUnits + 1, quote, leastFee) - BigInt.one,
          receives: payable.receives,
        );
      }

      if (payable.totalZat <= totalZat) return payable;
      units = bounded(estimate, units - 1);
    }
    throw const PrivateUsdNoQuoteFitsException();
  }

  // What [basis]'s price buys with [totalZat], less [basis]'s fee or the
  // least one there is, and its open fee with that payment's network fee
  // where it asks one. A deposit pays the maker's network cost on top of
  // the amount, at the same price.
  static BigInt _unitsFor(
    BigInt totalZat,
    rust.ApiForwardQuote basis,
    BigInt leastFeeZat,
  ) {
    if (basis.depositZat <= BigInt.zero) {
      throw const PrivateUsdNoQuoteFitsException();
    }
    final (amount, cost) = _priced(basis);
    var depositZat = totalZat - _feesZat(basis, leastFeeZat);
    if (depositZat < BigInt.zero) depositZat = BigInt.zero;
    return depositZat * (amount + cost) ~/ basis.depositZat - cost;
  }

  // The least total that [_unitsFor] prices at [units] or more.
  static BigInt _zatFor(
    int units,
    rust.ApiForwardQuote basis,
    BigInt leastFee,
  ) {
    final (amount, cost) = _priced(basis);
    final depositZat =
        ((BigInt.from(units) + cost) * basis.depositZat +
            amount +
            cost -
            BigInt.one) ~/
        (amount + cost);
    return depositZat + _feesZat(basis, leastFee);
  }

  // [basis]'s amount and the maker's network cost on top of it.
  static (BigInt, BigInt) _priced(rust.ApiForwardQuote basis) => (
    BigInt.parse(basis.amount),
    basis.networkCost == null ? BigInt.zero : BigInt.parse(basis.networkCost!),
  );

  // The fees a total pays beside the deposit: its network fee, or the least
  // one there is, and the open fee with its payment's network fee where
  // [basis] asks one.
  static BigInt _feesZat(rust.ApiForwardQuote basis, BigInt leastFeeZat) {
    final openFee = basis.openFeeZat == null
        ? BigInt.zero
        : basis.openFeeZat! + (basis.openFeeNetworkZat ?? leastFeeZat);
    return (basis.depositFeeZat ?? leastFeeZat) + openFee;
  }

  static PrivateUsdZecQuote _payable(rust.ApiForwardQuote quote, int units) {
    // An open fee no one transaction can pay leaves the deposit unpaid too.
    final feeUnpayable =
        quote.openFeeZat != null && quote.openFeeNetworkZat == null;
    if (quote.depositFeeZat == null ||
        quote.maxTotalZat == null ||
        feeUnpayable) {
      throw const rust.ApiPrivateUsdError(
        code: rust.ApiPrivateUsdErrorCode.depositUnpayable,
        message: 'no fee estimate for the deposit',
      );
    }
    return PrivateUsdZecQuote(quote: quote, requestedUnits: units);
  }
}
