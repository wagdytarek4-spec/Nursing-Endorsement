import 'dart:convert';
import '../platform/web_platform.dart' as web_platform;

class LabScanResult {
  final String? dateIso; // YYYY-MM-DD
  final Map<String, String> values;
  const LabScanResult({this.dateIso, required this.values});
}

class ImagingScanResult {
  final String type; // X-ray, Echo, Cranial U/S, Abd. U/S, Hip U/S, Other
  final String? date;
  final String? consultant;
  final String result;
  const ImagingScanResult({
    required this.type,
    this.date,
    this.consultant,
    required this.result,
  });
}

/// Extracts the first JSON object from a raw AI response (handling markdown fences).
Map<String, dynamic>? extractJsonObject(String raw) {
  var clean = raw.trim();
  if (clean.isEmpty) return null;
  final fenceMatch =
      RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false)
          .firstMatch(clean);
  if (fenceMatch != null) {
    clean = fenceMatch.group(1)!.trim();
  }
  final start = clean.indexOf('{');
  final end = clean.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try {
    final decoded = jsonDecode(clean.substring(start, end + 1));
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
  } catch (_) {}
  return null;
}

String _extractCandidateText(String responseBody) {
  try {
    final root = jsonDecode(responseBody);
    if (root is! Map) return '';
    final candidates = root['candidates'];
    if (candidates is! List || candidates.isEmpty) return '';
    final first = candidates.first;
    if (first is! Map) return '';
    final content = first['content'];
    if (content is! Map) return '';
    final parts = content['parts'];
    if (parts is! List) return '';
    return parts
        .whereType<Map>()
        .map((p) => (p['text'] ?? '').toString())
        .join('\n')
        .trim();
  } catch (_) {
    return '';
  }
}

String _extractApiError(String responseBody, int status) {
  try {
    final root = jsonDecode(responseBody);
    if (root is Map && root['error'] is Map) {
      final msg = root['error']['message']?.toString();
      if (msg != null && msg.isNotEmpty) return msg;
    }
  } catch (_) {}
  return 'Request failed (HTTP $status)';
}

/// Parses a structured lab JSON object returned by Gemini.
LabScanResult parseLabScanJson(String aiText) {
  final obj = extractJsonObject(aiText);
  if (obj == null) {
    throw const FormatException('Could not parse lab results from the photo.');
  }
  final rawDate = (obj['date'] ?? '').toString().trim();
  final dateIso = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate)
      ? rawDate
      : null;
  final values = <String, String>{};
  final rawLabs = obj['labs'];
  if (rawLabs is Map) {
    for (final e in rawLabs.entries) {
      final k = e.key.toString().trim();
      final v = e.value?.toString().trim() ?? '';
      if (k.isNotEmpty && v.isNotEmpty && v.toLowerCase() != 'null') {
        values[k] = v;
      }
    }
  }
  return LabScanResult(dateIso: dateIso, values: values);
}

/// Parses a structured imaging JSON object returned by Gemini.
ImagingScanResult parseImagingScanJson(String aiText) {
  final obj = extractJsonObject(aiText);
  if (obj == null) {
    throw const FormatException(
        'Could not parse imaging findings from the photo.');
  }
  const allowed = [
    'X-ray',
    'Echo',
    'Cranial U/S',
    'Abd. U/S',
    'Hip U/S',
    'Other',
  ];
  final rawType = (obj['type'] ?? 'Other').toString().trim();
  final normalized = allowed.firstWhere(
    (x) => x.toLowerCase() == rawType.toLowerCase(),
    orElse: () {
      final l = rawType.toLowerCase();
      if (l.contains('x-ray') || l.contains('xray') || l.contains('cxr')) {
        return 'X-ray';
      }
      if (l.contains('echo')) return 'Echo';
      if (l.contains('cranial') || l.contains('transfont')) return 'Cranial U/S';
      if (l.contains('abd') || l.contains('renal')) return 'Abd. U/S';
      if (l.contains('hip')) return 'Hip U/S';
      return 'Other';
    },
  );
  final rawDate = (obj['date'] ?? '').toString().trim();
  final rawConsultant = (obj['consultant'] ?? '').toString().trim();
  final rawResult = (obj['result'] ?? '').toString().trim();
  return ImagingScanResult(
    type: normalized,
    date: rawDate.isEmpty || rawDate.toLowerCase() == 'null' ? null : rawDate,
    consultant: rawConsultant.isEmpty || rawConsultant.toLowerCase() == 'null'
        ? null
        : rawConsultant,
    result: rawResult,
  );
}

Future<String> _callGeminiVision({
  required String apiKey,
  required web_platform.PickedImage image,
  required String prompt,
}) async {
  final key = apiKey.trim();
  if (key.isEmpty) {
    throw StateError(
      'Add your Gemini API key in Account settings first to enable photo scanning.',
    );
  }
  final url =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${Uri.encodeQueryComponent(key)}';
  final payload = jsonEncode({
    'contents': [
      {
        'parts': [
          {'text': prompt},
          {
            'inline_data': {
              'mime_type': image.mimeType,
              'data': image.base64Data,
            },
          },
        ],
      },
    ],
    'generationConfig': {
      'temperature': 0.1,
      'responseMimeType': 'application/json',
    },
  });

  final res = await web_platform.postJson(url, payload);
  if (res.status < 200 || res.status >= 300) {
    throw StateError(_extractApiError(res.body, res.status));
  }
  final text = _extractCandidateText(res.body);
  if (text.isEmpty) {
    throw StateError('Empty response from Gemini. Try a clearer photo.');
  }
  return text;
}

Future<LabScanResult> scanLabPhoto({
  required String apiKey,
  required web_platform.PickedImage image,
  required List<String> knownLabNames,
}) async {
  final prompt = '''
You are a medical lab report extractor. Read this photo of a printed or handwritten lab result sheet and extract ONLY the test values clearly visible.
Prefer matching these exact test names when applicable: ${knownLabNames.join(', ')}.
Common aliases: HGB/Hemoglobin -> Hb, WBC -> TLC, Platelets -> PLT, Creatinine -> Creat, Sodium -> Na, Potassium -> K, Calcium -> Ca, Procalcitonin -> Procal, Total Bilirubin -> TSB, Direct Bilirubin -> DSB.
If another clear lab test is present, include it with its short standard name.
Return STRICT JSON only in this exact schema:
{
  "date": "YYYY-MM-DD or null if unreadable",
  "labs": {
    "Hb": "12.4",
    "PLT": "210"
  }
}
Do NOT invent values. Include numbers/results only (keep units only if essential).''';

  final text = await _callGeminiVision(
    apiKey: apiKey,
    image: image,
    prompt: prompt,
  );
  return parseLabScanJson(text);
}

Future<ImagingScanResult> scanImagingPhoto({
  required String apiKey,
  required web_platform.PickedImage image,
}) async {
  final prompt = '''
You are a medical radiology/imaging report extractor. Read this photo of a printed or handwritten imaging report (Echo, X-ray, Cranial U/S, Abdominal U/S, Hip U/S, CT, etc.).
Summarize the key findings clearly and concisely in English (preserving exact medical numbers/measurements).
Return STRICT JSON only in this exact schema:
{
  "type": "One of: X-ray | Echo | Cranial U/S | Abd. U/S | Hip U/S | Other",
  "date": "YYYY-MM-DD HH:MM or YYYY-MM-DD or null",
  "consultant": "Reporting doctor / consultant name or null",
  "result": "Concise findings summary"
}
Do NOT invent information.''';

  final text = await _callGeminiVision(
    apiKey: apiKey,
    image: image,
    prompt: prompt,
  );
  return parseImagingScanJson(text);
}
