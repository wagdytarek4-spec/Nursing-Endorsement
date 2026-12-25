import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/medicus_theme.dart';
import '../../../models/patient.dart';
import '../../../state/app_state.dart';
import '../../../state/patient_store.dart';
import 'patient_common.dart';

class _AnatomicalSite {
  final String key;
  final String label;
  /// Normalized coordinates (0..1) on the supine baby body canvas.
  /// Anatomical RIGHT (baby's right) is on viewer's LEFT (`x < 0.5`).
  final double x;
  final double y;

  const _AnatomicalSite(this.key, this.label, this.x, this.y);
}

class _ConnectionTypeSpec {
  final String type;
  final String shortLabel;
  final String arabicHint;
  final IconData icon;
  final Color color;
  final bool needsXray;
  final String sizeHint;
  final String depthHint;
  final List<_AnatomicalSite> sites;

  const _ConnectionTypeSpec({
    required this.type,
    required this.shortLabel,
    required this.arabicHint,
    required this.icon,
    required this.color,
    required this.sizeHint,
    required this.depthHint,
    required this.sites,
    this.needsXray = false,
  });
}

/// Complete catalog of NICU connections with exact anatomical pin coordinates
/// on the supine newborn body map (baby's RIGHT = viewer LEFT).
const List<_ConnectionTypeSpec> _connectionSpecs = [
  _ConnectionTypeSpec(
    type: 'Central Line (CVC)',
    shortLabel: 'Central Line',
    arabicHint: 'السنتر لاين / CVC',
    icon: Icons.hub_outlined,
    color: Color(0xFF0284C7),
    needsXray: true,
    sizeHint: 'e.g. 4Fr Double Lumen',
    depthHint: 'e.g. 5.0 cm · X-ray confirmed',
    sites: [
      _AnatomicalSite('r_ijv', 'Right Neck (IJV)', 0.445, 0.368),
      _AnatomicalSite('l_ijv', 'Left Neck (IJV)', 0.555, 0.368),
      _AnatomicalSite('r_subclavian', 'Right Subclavian', 0.415, 0.402),
      _AnatomicalSite('l_subclavian', 'Left Subclavian', 0.585, 0.402),
      _AnatomicalSite('r_picc', 'Right Arm (PICC)', 0.30, 0.46),
      _AnatomicalSite('l_picc', 'Left Arm (PICC)', 0.70, 0.46),
      _AnatomicalSite('r_femoral', 'Right Femoral', 0.435, 0.675),
      _AnatomicalSite('l_femoral', 'Left Femoral', 0.565, 0.675),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Umbilical Catheter',
    shortLabel: 'Umbilical',
    arabicHint: 'قسطرة السرة / UVC',
    icon: Icons.radio_button_checked_rounded,
    color: Color(0xFF0D9488),
    needsXray: true,
    sizeHint: 'e.g. 3.5Fr / 5Fr Dual',
    depthHint: 'e.g. 8.5 cm',
    sites: [
      _AnatomicalSite('umb_uvc', 'Umbilical Stump (UVC)', 0.50, 0.558),
      _AnatomicalSite('umb_uac', 'Umbilical Stump (UAC)', 0.50, 0.575),
      _AnatomicalSite('umb_dual', 'Umbilical Stump (UVC + UAC)', 0.50, 0.565),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Ryle Tube (NG / OG)',
    shortLabel: 'Ryle Tube',
    arabicHint: 'الرايل / NG - OG',
    icon: Icons.cable_rounded,
    color: Color(0xFFD97706),
    sizeHint: 'e.g. 5Fr / 6Fr',
    depthHint: 'e.g. 14 cm',
    sites: [
      _AnatomicalSite('r_nostril_ng', 'Right Nostril (NG)', 0.483, 0.308),
      _AnatomicalSite('l_nostril_ng', 'Left Nostril (NG)', 0.517, 0.308),
      _AnatomicalSite('mouth_og', 'Mouth (OG)', 0.50, 0.338),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Chest Tube / Drain',
    shortLabel: 'Chest Tube',
    arabicHint: 'أنبوبة صدرية',
    icon: Icons.air_rounded,
    color: Color(0xFFE11D48),
    needsXray: true,
    sizeHint: 'e.g. 8Fr / 10Fr Pigtail',
    depthHint: 'e.g. 4 cm · Underwater seal',
    sites: [
      _AnatomicalSite('r_4ics', 'Right 4th ICS', 0.395, 0.47),
      _AnatomicalSite('l_4ics', 'Left 4th ICS', 0.605, 0.47),
      _AnatomicalSite('r_axillary', 'Right Mid-Axillary', 0.37, 0.495),
      _AnatomicalSite('l_axillary', 'Left Mid-Axillary', 0.63, 0.495),
      _AnatomicalSite('subcostal', 'Epigastric / Drain', 0.50, 0.51),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Peripheral IV (PIV)',
    shortLabel: 'Peripheral IV',
    arabicHint: 'كانيولا / PIV',
    icon: Icons.vaccines_outlined,
    color: Color(0xFF7C3AED),
    sizeHint: 'e.g. 24G Yellow / 26G',
    depthHint: 'e.g. Patent · secured',
    sites: [
      _AnatomicalSite('r_hand', 'Right Hand', 0.26, 0.388),
      _AnatomicalSite('l_hand', 'Left Hand', 0.74, 0.388),
      _AnatomicalSite('r_forearm', 'Right Forearm', 0.29, 0.445),
      _AnatomicalSite('l_forearm', 'Left Forearm', 0.71, 0.445),
      _AnatomicalSite('r_foot', 'Right Foot', 0.395, 0.84),
      _AnatomicalSite('l_foot', 'Left Foot', 0.605, 0.84),
      _AnatomicalSite('r_leg', 'Right Leg', 0.375, 0.765),
      _AnatomicalSite('l_leg', 'Left Leg', 0.625, 0.765),
      _AnatomicalSite('scalp', 'Scalp Vein', 0.43, 0.215),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Endotracheal Tube (ETT)',
    shortLabel: 'ETT',
    arabicHint: 'أنبوبة حنجرية',
    icon: Icons.healing_outlined,
    color: Color(0xFF2563EB),
    needsXray: true,
    sizeHint: 'e.g. 3.0 mm ID',
    depthHint: 'e.g. 7.5 cm at lip',
    sites: [
      _AnatomicalSite('ett_oral', 'Mouth (Oral ETT)', 0.50, 0.338),
      _AnatomicalSite('ett_r_nasal', 'Right Nostril (Nasal ETT)', 0.483, 0.308),
      _AnatomicalSite('ett_l_nasal', 'Left Nostril (Nasal ETT)', 0.517, 0.308),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Foley Catheter',
    shortLabel: 'Foley',
    arabicHint: 'قسطرة بول',
    icon: Icons.water_drop_outlined,
    color: Color(0xFF4F46E5),
    sizeHint: 'e.g. 5Fr / 6Fr',
    depthHint: 'e.g. Clear urine output',
    sites: [
      _AnatomicalSite('urethral', 'Urethral', 0.50, 0.725),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Pulse Ox / Monitor',
    shortLabel: 'Pulse Ox',
    arabicHint: 'مونيتور / بالص',
    icon: Icons.monitor_heart_outlined,
    color: Color(0xFF16A34A),
    sizeHint: 'e.g. Neonatal probe',
    depthHint: 'e.g. Rotate q4h',
    sites: [
      _AnatomicalSite('po_r_hand', 'Right Hand (Pre-ductal)', 0.26, 0.388),
      _AnatomicalSite('po_l_hand', 'Left Hand', 0.74, 0.388),
      _AnatomicalSite('po_r_foot', 'Right Foot (Post-ductal)', 0.395, 0.84),
      _AnatomicalSite('po_l_foot', 'Left Foot', 0.605, 0.84),
      _AnatomicalSite('ecg_chest', 'Chest ECG Leads', 0.50, 0.445),
    ],
  ),
  _ConnectionTypeSpec(
    type: 'Other',
    shortLabel: 'Other',
    arabicHint: 'تركيب آخر',
    icon: Icons.add_circle_outline_rounded,
    color: Color(0xFF64748B),
    sizeHint: 'e.g. Size / spec',
    depthHint: 'e.g. Depth / fixation',
    sites: [
      _AnatomicalSite('other_r_chest', 'Right Chest', 0.41, 0.46),
      _AnatomicalSite('other_l_chest', 'Left Chest', 0.59, 0.46),
      _AnatomicalSite('other_abdomen', 'Abdomen', 0.50, 0.535),
      _AnatomicalSite('other_r_arm', 'Right Arm', 0.29, 0.445),
      _AnatomicalSite('other_l_arm', 'Left Arm', 0.71, 0.445),
      _AnatomicalSite('other_r_leg', 'Right Leg', 0.375, 0.765),
      _AnatomicalSite('other_l_leg', 'Left Leg', 0.625, 0.765),
    ],
  ),
];

_ConnectionTypeSpec _specForType(String rawType) {
  final t = rawType.trim().toLowerCase();
  for (final s in _connectionSpecs) {
    if (s.type.toLowerCase() == t || s.shortLabel.toLowerCase() == t) return s;
  }
  if (t.contains('cvc') || t.contains('central') || t.contains('picc')) {
    return _connectionSpecs[0];
  }
  if (t.contains('uvc') || t.contains('uac') || t.contains('umbil')) {
    return _connectionSpecs[1];
  }
  if (t.contains('ryle') || t.contains('ngt') || t.contains('ogt') || t.contains('ng ')) {
    return _connectionSpecs[2];
  }
  if (t.contains('chest') || t.contains('drain')) return _connectionSpecs[3];
  if (t.contains('piv') || t.contains('peripheral') || t.contains('cannula') || t.contains('iv')) {
    return _connectionSpecs[4];
  }
  if (t.contains('ett') || t.contains('endotrach')) return _connectionSpecs[5];
  if (t.contains('foley') || t.contains('urin')) return _connectionSpecs[6];
  if (t.contains('pulse') || t.contains('spo2') || t.contains('ecg') || t.contains('monitor')) {
    return _connectionSpecs[7];
  }
  return _connectionSpecs.last;
}

_AnatomicalSite? _findSiteForRecord(Map<String, dynamic> rec) {
  final siteKey = (rec['siteKey'] ?? '').toString().trim();
  final location = (rec['location'] ?? '').toString().trim().toLowerCase();
  if (siteKey.isNotEmpty) {
    for (final spec in _connectionSpecs) {
      for (final s in spec.sites) {
        if (s.key == siteKey) return s;
      }
    }
  }
  if (location.isNotEmpty) {
    for (final spec in _connectionSpecs) {
      for (final s in spec.sites) {
        if (s.label.toLowerCase() == location) return s;
      }
    }
  }
  final spec = _specForType((rec['type'] ?? '').toString());
  if (spec.sites.isNotEmpty) return spec.sites.first;
  return null;
}

/// Interactive visual Connections / Lines module with a supine newborn body
/// diagram showing exact insertion sites, mandatory location selection, and
/// complete clinical handover assessment details.
class ConnectionVisualSection extends StatefulWidget {
  final Patient patient;
  final bool readOnly;

  const ConnectionVisualSection({
    super.key,
    required this.patient,
    this.readOnly = false,
  });

  @override
  State<ConnectionVisualSection> createState() =>
      _ConnectionVisualSectionState();
}

class _ConnectionVisualSectionState extends State<ConnectionVisualSection> {
  bool _formOpen = false;
  int? _editIndex;
  String _selectedType = _connectionSpecs.first.type;
  String _selectedSiteKey = '';
  String _selectedLocation = '';
  bool _patency = true;
  bool _siteClean = true;
  String? _validationErr;

  final _customType = TextEditingController();
  final _size = TextEditingController();
  final _depth = TextEditingController();
  final _infusion = TextEditingController();
  final _date = TextEditingController();
  final _performedBy = TextEditingController();

  Patient get p => widget.patient;
  _ConnectionTypeSpec get _activeSpec => _specForType(_selectedType);

  @override
  void dispose() {
    _customType.dispose();
    _size.dispose();
    _depth.dispose();
    _infusion.dispose();
    _date.dispose();
    _performedBy.dispose();
    super.dispose();
  }

  void _openForm({int? editIndex, String? preselectType}) {
    final items = p.records('connections');
    final ex = (editIndex != null && editIndex < items.length)
        ? items[editIndex]
        : null;
    final rawType = (ex?['type'] ?? preselectType ?? _connectionSpecs.first.type)
        .toString();
    final spec = _specForType(rawType);
    final site = ex != null ? _findSiteForRecord(ex) : null;

    setState(() {
      _formOpen = true;
      _editIndex = editIndex;
      _selectedType = spec.type;
      _selectedSiteKey = (ex?['siteKey'] ?? site?.key ?? '').toString();
      _selectedLocation = (ex?['location'] ?? site?.label ?? '').toString();
      _customType.text = spec.type == 'Other' ? rawType : '';
      _size.text = (ex?['size'] ?? '').toString();
      _depth.text = (ex?['secured'] ?? '').toString();
      _infusion.text = (ex?['infusion'] ?? ex?['notes'] ?? '').toString();
      _date.text = (ex?['date'] ?? formatIsoDateTime(DateTime.now())).toString();
      _performedBy.text =
          (ex?['performedBy'] ?? p.g('consultant')).toString();
      _patency = ex?['patency'] != false;
      _siteClean = ex?['siteClean'] != false;
      _validationErr = null;
    });
  }

  void _selectType(_ConnectionTypeSpec spec) {
    setState(() {
      _selectedType = spec.type;
      _selectedSiteKey = '';
      _selectedLocation = '';
      _validationErr = null;
      if (!_formOpen && !widget.readOnly) {
        _formOpen = true;
        _editIndex = null;
        _date.text = formatIsoDateTime(DateTime.now());
        _performedBy.text = p.g('consultant');
      }
    });
  }

  void _selectSite(_AnatomicalSite site) {
    setState(() {
      _selectedSiteKey = site.key;
      _selectedLocation = site.label;
      _validationErr = null;
    });
  }

  void _save() {
    final finalType = _selectedType == 'Other' && _customType.text.trim().isNotEmpty
        ? _customType.text.trim()
        : _selectedType;
    if (_selectedLocation.trim().isEmpty) {
      setState(() {
        _validationErr =
            'Please choose the exact anatomical location & side where it is placed (required).';
      });
      return;
    }

    final items = p.records('connections');
    final ex = (_editIndex != null && _editIndex! < items.length)
        ? items[_editIndex!]
        : null;
    final record = <String, dynamic>{
      'type': finalType,
      'siteKey': _selectedSiteKey,
      'location': _selectedLocation.trim(),
      'size': _size.text.trim(),
      'secured': _depth.text.trim(),
      'patency': _patency,
      'siteClean': _siteClean,
      'infusion': _infusion.text.trim(),
      'date': _date.text.trim(),
      'performedBy': _performedBy.text.trim(),
      'by': ex?['by'] ?? appState.currentUserName,
      'createdAt': ex?['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
    };

    if (_editIndex != null && _editIndex! < items.length) {
      items[_editIndex!] = record;
    } else {
      items.add(record);
    }
    patientStore.updateField(p, 'connections', jsonEncode(items),
        immediate: true);
    setState(() {
      _formOpen = false;
      _editIndex = null;
      _validationErr = null;
    });
  }

  void _closeForm() => setState(() {
        _formOpen = false;
        _editIndex = null;
        _validationErr = null;
      });

  Widget _typeStrip() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          for (final spec in _connectionSpecs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: widget.readOnly ? null : () => _selectType(spec),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 98,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
                  decoration: BoxDecoration(
                    color: _selectedType == spec.type && _formOpen
                        ? spec.color.withValues(
                            alpha: MC.isDark(context) ? 0.25 : 0.12)
                        : MC.surfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selectedType == spec.type && _formOpen
                          ? spec.color
                          : MC.borderOf(context),
                      width: _selectedType == spec.type && _formOpen ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: spec.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(spec.icon, color: spec.color, size: 19),
                          ),
                          if (_selectedType == spec.type && _formOpen)
                            Positioned(
                              right: -5,
                              top: -5,
                              child: Icon(Icons.check_circle,
                                  size: 15, color: spec.color),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        spec.shortLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _selectedType == spec.type && _formOpen
                              ? spec.color
                              : MC.textOf(context),
                        ),
                      ),
                      Text(
                        spec.arabicHint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9,
                          color: MC.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bodyMapCard(List<Map<String, dynamic>> items) {
    final activeSite = _formOpen && _selectedSiteKey.isNotEmpty
        ? _activeSpec.sites
            .where((s) => s.key == _selectedSiteKey)
            .firstOrNull
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MC.isDark(context)
            ? const Color(0xFF0F1F2E)
            : const Color(0xFFF4F8FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MC.borderOf(context)),
      ),
      child: Column(
        children: [
          Row(children: [
            Icon(Icons.child_care_rounded, size: 18, color: MC.accentOf(context)),
            const SizedBox(width: 6),
            Text(
              'Interactive Body Map',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: MC.headingOf(context),
              ),
            ),
            const Spacer(),
            Text(
              'R = Baby Right · L = Baby Left',
              style: TextStyle(fontSize: 10, color: MC.mutedOf(context)),
            ),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 360,
            width: double.infinity,
            child: LayoutBuilder(builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              // Centered 3:4 portrait box locked to the actual baby image aspect ratio.
              final maxImgW = w * 0.52;
              final imgH = (maxImgW * 4 / 3) <= h ? (maxImgW * 4 / 3) : h;
              final imgW = imgH * 3 / 4;
              final imgLeft = (w - imgW) / 2;
              final imgTop = (h - imgH) / 2;
              final calloutMaxW = ((imgLeft - 8).clamp(78.0, 190.0));

              Offset pinOffset(_AnatomicalSite s) =>
                  Offset(imgLeft + imgW * s.x, imgTop + imgH * s.y);

              // Split saved markers cleanly into left/right callout stacks.
              final leftEntries = <(int, Map<String, dynamic>, _AnatomicalSite)>[];
              final rightEntries = <(int, Map<String, dynamic>, _AnatomicalSite)>[];
              for (var idx = 0; idx < items.length; idx++) {
                final rec = items[idx];
                final s = _findSiteForRecord(rec);
                if (s == null) continue;
                if (s.x <= 0.5) {
                  leftEntries.add((idx, rec, s));
                } else {
                  rightEntries.add((idx, rec, s));
                }
              }
              leftEntries.sort((a, b) => a.$3.y.compareTo(b.$3.y));
              rightEntries.sort((a, b) => a.$3.y.compareTo(b.$3.y));

              final leaderSegments = <_LeaderSegment>[];
              final leftStep = leftEntries.isEmpty
                  ? 80.0
                  : (h - 24) / leftEntries.length.clamp(1, 5);
              for (var i = 0; i < leftEntries.length && i < 5; i++) {
                final (_, rec, s) = leftEntries[i];
                final spec = _specForType((rec['type'] ?? '').toString());
                final pin = pinOffset(s);
                final cardY = (14 + i * leftStep + 26).clamp(24.0, h - 24.0);
                leaderSegments.add(_LeaderSegment(
                  from: pin,
                  elbow: Offset(imgLeft - 4, pin.dy),
                  to: Offset(calloutMaxW, cardY),
                  color: spec.color,
                ));
              }
              final rightStep = rightEntries.isEmpty
                  ? 80.0
                  : (h - 24) / rightEntries.length.clamp(1, 5);
              for (var i = 0; i < rightEntries.length && i < 5; i++) {
                final (_, rec, s) = rightEntries[i];
                final spec = _specForType((rec['type'] ?? '').toString());
                final pin = pinOffset(s);
                final cardY = (14 + i * rightStep + 26).clamp(24.0, h - 24.0);
                leaderSegments.add(_LeaderSegment(
                  from: pin,
                  elbow: Offset(imgLeft + imgW + 4, pin.dy),
                  to: Offset(w - calloutMaxW, cardY),
                  color: spec.color,
                ));
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Real medical-editorial newborn incubator illustration
                  Positioned(
                    left: imgLeft,
                    top: imgTop,
                    width: imgW,
                    height: imgH,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/images/nicu_baby_map.jpg',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  // Crisp anatomical R / L labels on crib edges
                  Positioned(
                    left: imgLeft + 6,
                    top: imgTop + 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'R',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: imgLeft + 6,
                    top: imgTop + 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'L',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                  // Leader lines from pins directly to side callout boxes
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _LeaderLinesPainter(leaderSegments),
                      ),
                    ),
                  ),
                  // Available selectable site dots while adding/editing
                  if (_formOpen)
                    for (final site in _activeSpec.sites)
                      Builder(builder: (_) {
                        final pt = pinOffset(site);
                        final isSel = site.key == _selectedSiteKey;
                        return Positioned(
                          left: pt.dx - 12,
                          top: pt.dy - 12,
                          child: GestureDetector(
                            onTap: () => _selectSite(site),
                            child: Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSel
                                    ? _activeSpec.color.withValues(alpha: 0.30)
                                    : Colors.white.withValues(alpha: 0.78),
                                border: Border.all(
                                  color: _activeSpec.color,
                                  width: isSel ? 2.5 : 1.4,
                                ),
                                boxShadow: isSel
                                    ? [
                                        BoxShadow(
                                          color: _activeSpec.color
                                              .withValues(alpha: 0.5),
                                          blurRadius: 10,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Container(
                                width: isSel ? 10 : 6,
                                height: isSel ? 10 : 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _activeSpec.color,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  // Saved connection pins (glowing colored dots on the baby)
                  for (final rec in items)
                    Builder(builder: (_) {
                      final site = _findSiteForRecord(rec);
                      if (site == null) return const SizedBox.shrink();
                      final spec = _specForType((rec['type'] ?? '').toString());
                      final pt = pinOffset(site);
                      return Positioned(
                        left: pt.dx - 9,
                        top: pt.dy - 9,
                        child: Tooltip(
                          message:
                              '${spec.shortLabel} · ${site.label}${(rec['size'] ?? '').toString().isNotEmpty ? ' · ${rec['size']}' : ''}',
                          child: Container(
                            width: 18,
                            height: 18,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: spec.color.withValues(alpha: 0.28),
                            ),
                            child: Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: spec.color,
                                border:
                                    Border.all(color: Colors.white, width: 1.8),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  // Rich callout cards on Left margin (baby RIGHT side)
                  for (var i = 0; i < leftEntries.length && i < 5; i++)
                    Positioned(
                      left: 0,
                      top: (14 + i * leftStep).clamp(0.0, h - 64.0),
                      child: _calloutChip(
                        leftEntries[i].$2,
                        maxWidth: calloutMaxW,
                        onTap: widget.readOnly
                            ? null
                            : () => _openForm(editIndex: leftEntries[i].$1),
                      ),
                    ),
                  // Rich callout cards on Right margin (baby LEFT side)
                  for (var i = 0; i < rightEntries.length && i < 5; i++)
                    Positioned(
                      right: 0,
                      top: (14 + i * rightStep).clamp(0.0, h - 64.0),
                      child: _calloutChip(
                        rightEntries[i].$2,
                        maxWidth: calloutMaxW,
                        onTap: widget.readOnly
                            ? null
                            : () => _openForm(editIndex: rightEntries[i].$1),
                      ),
                    ),
                ],
              );
            }),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: activeSite != null
                  ? _activeSpec.color.withValues(alpha: 0.14)
                  : MC.surfaceOf(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: activeSite != null
                    ? _activeSpec.color
                    : MC.borderOf(context),
              ),
            ),
            child: Text(
              activeSite != null
                  ? 'Selected: ${_activeSpec.shortLabel} → ${activeSite.label}'
                  : (_formOpen
                      ? 'Tap a dot on the baby or choose a location below'
                      : items.isEmpty
                          ? 'No active lines yet — tap a connection type above to add'
                          : '${items.length} active connection(s) plotted on map'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: activeSite != null
                    ? _activeSpec.color
                    : MC.mutedOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _calloutChip(
    Map<String, dynamic> rec, {
    required double maxWidth,
    VoidCallback? onTap,
  }) {
    final spec = _specForType((rec['type'] ?? '').toString());
    final loc = (rec['location'] ?? '').toString().trim();
    final size = (rec['size'] ?? '').toString().trim();
    final depth = (rec['secured'] ?? '').toString().trim();
    final inf = (rec['infusion'] ?? rec['notes'] ?? '').toString().trim();
    final specLine = [
      if (size.isNotEmpty) size,
      if (depth.isNotEmpty) '@ $depth',
    ].join(' ');
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: MC.surfaceOf(context).withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: spec.color.withValues(alpha: 0.72), width: 1.1),
          boxShadow: [
            BoxShadow(
              color: spec.color.withValues(alpha: 0.14),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              spec.shortLabel.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.8,
                fontWeight: FontWeight.w800,
                color: spec.color,
                letterSpacing: 0.2,
              ),
            ),
            if (loc.isNotEmpty)
              Text(
                loc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8.3,
                  fontWeight: FontWeight.w600,
                  color: MC.textOf(context),
                ),
              ),
            if (specLine.isNotEmpty)
              Text(
                specLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 7.8, color: MC.mutedOf(context)),
              ),
            if (inf.isNotEmpty)
              Text(
                inf,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 7.5, color: MC.mutedOf(context)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailsForm() {
    final spec = _activeSpec;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: spec.color.withValues(alpha: 0.5), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(spec.icon, color: spec.color, size: 19),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                _editIndex == null
                    ? 'Mandatory Connection Details (*)'
                    : 'Edit Connection Details (*)',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: MC.headingOf(context),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: _closeForm,
              icon: const Icon(Icons.close, size: 18),
            ),
          ]),
          const SizedBox(height: 10),
          if (spec.type == 'Other') ...[
            TextField(
              controller: _customType,
              decoration: const InputDecoration(
                labelText: 'Connection name *',
                hintText: 'e.g. Arterial line, Drain...',
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            'Anatomical Location & Side * (required)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _validationErr != null
                  ? const Color(0xFFDC2626)
                  : MC.headingOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final site in spec.sites)
                ChoiceChip(
                  label: Text(
                    site.label,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  selected: _selectedSiteKey == site.key,
                  selectedColor: spec.color.withValues(alpha: 0.18),
                  onSelected: (_) => _selectSite(site),
                ),
            ],
          ),
          if (_validationErr != null) ...[
            const SizedBox(height: 6),
            Text(
              _validationErr!,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _size,
                decoration: InputDecoration(
                  labelText: 'Size / Spec',
                  hintText: spec.sizeHint,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _depth,
                decoration: InputDecoration(
                  labelText: 'Depth / Secured at',
                  hintText: spec.depthHint,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            'Clinical Handover Assessment',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: MC.headingOf(context),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _patency,
                  onChanged: (v) => setState(() => _patency = v ?? true),
                  title: const Text(
                    'Patency: Good backflow, flushes easily',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _siteClean,
                  onChanged: (v) => setState(() => _siteClean = v ?? true),
                  title: const Text(
                    'Site: Dressing clean, dry & intact (no redness)',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _infusion,
            decoration: const InputDecoration(
              labelText: 'Infusion / Notes',
              hintText: 'e.g. TPN / Maintenance IV @ 4.5 mL/h',
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DatePickerTextField(
                controller: _date,
                label: 'Date & time inserted',
                includeTime: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _performedBy,
                decoration: const InputDecoration(
                  labelText: 'Performed by',
                  hintText: 'Dr. ... / RN ...',
                ),
              ),
            ),
          ]),
          if (spec.needsXray) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                ),
              ),
              child: const Row(children: [
                Icon(Icons.warning_amber_rounded,
                    size: 16, color: Color(0xFFD97706)),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Line / tube position should be confirmed via chest X-ray before use.',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            OutlinedButton(
              onPressed: _closeForm,
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _save,
              style: FilledButton.styleFrom(backgroundColor: spec.color),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Save & Verify'),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _savedConnectionCard(int index, Map<String, dynamic> c) {
    final spec = _specForType((c['type'] ?? '').toString());
    final loc = (c['location'] ?? '').toString().trim();
    final size = (c['size'] ?? '').toString().trim();
    final depth = (c['secured'] ?? '').toString().trim();
    final date = (c['date'] ?? '').toString().trim();
    final perf = (c['performedBy'] ?? '').toString().trim();
    final inf = (c['infusion'] ?? c['notes'] ?? '').toString().trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.readOnly ? null : () => _openForm(editIndex: index),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MC.borderOf(context)),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border(left: BorderSide(color: spec.color, width: 4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: spec.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(spec.icon, color: spec.color, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (c['type'] ?? '').toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      if (loc.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        StatusChip(
                          loc,
                          spec.color,
                          icon: Icons.location_on_outlined,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (size.isNotEmpty) 'Size: $size',
                          if (depth.isNotEmpty) 'Depth: $depth',
                          if (date.isNotEmpty) date,
                        ].join(' · '),
                        style: TextStyle(fontSize: 11.5, color: MC.textOf(context)),
                      ),
                      if (inf.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          inf,
                          style: TextStyle(
                              fontSize: 11.5, color: MC.mutedOf(context)),
                        ),
                      ],
                      if (perf.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'By: $perf',
                          style: TextStyle(
                              fontSize: 11, color: MC.mutedOf(context)),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!widget.readOnly)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _openForm(editIndex: index),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: Colors.red),
                      onPressed: () {
                        final next = p.records('connections')..removeAt(index);
                        patientStore.updateField(
                          p,
                          'connections',
                          jsonEncode(next),
                          immediate: true,
                        );
                      },
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = p.records('connections');
    return SectionCard(
      title: 'Connections / Lines',
      trailing: items.isNotEmpty
          ? StatusChip('${items.length} active', MC.accentOf(context))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.readOnly) ...[
            Text(
              'Mandatory Choice — Tap to Add / Log',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: MC.headingOf(context),
              ),
            ),
            const SizedBox(height: 8),
            _typeStrip(),
            const SizedBox(height: 12),
          ],
          _bodyMapCard(items),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _formOpen && !widget.readOnly
                ? _detailsForm()
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty && !_formOpen)
            Text(
              'No connections recorded yet.',
              style: TextStyle(color: MC.mutedOf(context)),
            )
          else
            for (var i = 0; i < items.length; i++)
              _savedConnectionCard(i, items[i]),
          if (!widget.readOnly && !_formOpen)
            TextButton.icon(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add connection'),
            ),
        ],
      ),
    );
  }
}

class _LeaderSegment {
  final Offset from;
  final Offset elbow;
  final Offset to;
  final Color color;

  const _LeaderSegment({
    required this.from,
    required this.elbow,
    required this.to,
    required this.color,
  });
}

/// Draws crisp colored leader lines connecting each anatomical body pin
/// directly to its detailed side callout box.
class _LeaderLinesPainter extends CustomPainter {
  final List<_LeaderSegment> segments;
  _LeaderLinesPainter(this.segments);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in segments) {
      final path = Path()
        ..moveTo(s.from.dx, s.from.dy)
        ..lineTo(s.elbow.dx, s.elbow.dy)
        ..lineTo(s.to.dx, s.to.dy);

      // Soft outer halo for clear legibility over light/dark backgrounds
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawCircle(s.to, 3.0, Paint()..color = s.color);
    }
  }

  @override
  bool shouldRepaint(covariant _LeaderLinesPainter oldDelegate) => true;
}
