class ParsedSignal {
  final String asset;
  final String marketType;
  final String direction;
  final double entry;
  final List<double> takeProfits;
  final double stopLoss;
  final DateTime timestamp;
  final bool isFresh;

  ParsedSignal({
    required this.asset,
    required this.marketType,
    required this.direction,
    required this.entry,
    required this.takeProfits,
    required this.stopLoss,
    required this.timestamp,
    required this.isFresh,
  });

  @override
  String toString() {
    return 'ParsedSignal(asset: $asset, dir: $direction, entry: $entry, isFresh: $isFresh)';
  }
}

class SignalParser {
  static ParsedSignal parse(String text, {double maxSignalAgeMins = 45.0}) {
    final assetRegExp = RegExp(r'Asset:\s*([A-Z0-9]+)\s*[·•\-]\s*([A-Z0-9]+)');
    final marketRegExp = RegExp(r'Market:\s*(.+)');
    final directionRegExp = RegExp(r'Direction:\s*(BUY|SELL|LONG|SHORT)', caseSensitive: false);
    final entryRegExp = RegExp(r'Entry:\s*([0-9.]+)');
    final slRegExp = RegExp(r'(?:Stop\s*Loss|SL)\s*[:\-]?\s*([0-9.]+)', caseSensitive: false);
    final timestampRegExp = RegExp(r'(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}.*)');

    final assetMatch = assetRegExp.firstMatch(text);
    if (assetMatch == null) throw const FormatException('Missing Asset info');
    final asset = '${assetMatch.group(1)}${assetMatch.group(2)}';

    final marketMatch = marketRegExp.firstMatch(text);
    if (marketMatch == null) throw const FormatException('Missing Market info');
    final marketType = marketMatch.group(1)!.trim();

    final directionMatch = directionRegExp.firstMatch(text);
    if (directionMatch == null) throw const FormatException('Missing Direction');
    final rawDir = directionMatch.group(1)!.toUpperCase();
    final direction = (rawDir == 'LONG') ? 'BUY' : (rawDir == 'SHORT') ? 'SELL' : rawDir;

    final entryMatch = entryRegExp.firstMatch(text);
    if (entryMatch == null) throw const FormatException('Missing Entry price');
    final entry = double.parse(entryMatch.group(1)!);

    final tpRegExp = RegExp(r'TP[1-4]?\s*[:\-]?\s*([0-9.]+)', caseSensitive: false);
    final tpMatches = tpRegExp.allMatches(text).toList();
    if (tpMatches.isEmpty) throw const FormatException('Missing TP targets');

    final tps = [
      if (tpMatches.isNotEmpty) double.tryParse(tpMatches[0].group(1)!) ?? 0.0 else 0.0,
      if (tpMatches.length > 1) double.tryParse(tpMatches[1].group(1)!) ?? 0.0 else 0.0,
      if (tpMatches.length > 2) double.tryParse(tpMatches[2].group(1)!) ?? 0.0 else 0.0,
      if (tpMatches.length > 3) double.tryParse(tpMatches[3].group(1)!) ?? 0.0 else 0.0,
    ];

    final slMatch = slRegExp.firstMatch(text);
    if (slMatch == null) throw const FormatException('Missing Stop Loss');
    final stopLoss = double.parse(slMatch.group(1)!);

    // Try to extract the signal origin timestamp from the message text.
    // If it's there, we use it for freshness check.
    // If not, we treat the signal as fresh (received now from live Telegram feed).
    DateTime signalTime = DateTime.now();
    bool isFresh = true;

    final timeMatch = timestampRegExp.firstMatch(text);
    if (timeMatch != null) {
      try {
        final parsed = DateTime.parse(timeMatch.group(1)!);
        signalTime = parsed;
        // Check freshness: compare origin time vs now
        final ageMinutes = DateTime.now().toUtc().difference(signalTime.toUtc()).inMinutes.abs();
        isFresh = ageMinutes <= maxSignalAgeMins;
        print('[Parser] Signal age: ${ageMinutes} mins. Fresh: $isFresh (max: $maxSignalAgeMins mins)');
      } catch (e) {
        // Timestamp parse failed → treat as fresh (received now)
        print('[Parser] Timestamp parse failed, treating as fresh: $e');
        signalTime = DateTime.now();
        isFresh = true;
      }
    } else {
      print('[Parser] No timestamp in signal text → treating as fresh (live Telegram message)');
    }

    return ParsedSignal(
      asset: asset,
      marketType: marketType,
      direction: direction,
      entry: entry,
      takeProfits: tps,
      stopLoss: stopLoss,
      timestamp: signalTime,
      isFresh: isFresh,
    );
  }
}
