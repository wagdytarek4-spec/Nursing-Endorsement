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
      _AnatomicalSite('r_ijv', 'Right Neck (IJV)', 0.45, 0.305),
      _AnatomicalSite('l_ijv', 'Left Neck (IJV)', 0.55, 0.305),
      _AnatomicalSite('r_subclavian', 'Right Subclavian', 0.42, 0.355),
      _AnatomicalSite('l_subclavian', 'Left Subclavian', 0.58, 0.355),
      _AnatomicalSite('r_picc', 'Right Arm (PICC)', 0.28, 0.40),
      _AnatomicalSite('l_picc', 'Left Arm (PICC)', 0.72, 0.40),
      _AnatomicalSite('r_femoral', 'Right Femoral', 0.44, 0.64),
      _AnatomicalSite('l_femoral', 'Left Femoral', 0.56, 0.64),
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
      _AnatomicalSite('umb_uvc', 'Umbilical Stump (UVC)', 0.50, 0.525),
      _AnatomicalSite('umb_uac', 'Umbilical Stump (UAC)', 0.50, 0.545),
      _AnatomicalSite('umb_dual', 'Umbilical Stump (UVC + UAC)', 0.50, 0.535),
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
      _AnatomicalSite('r_nostril_ng', 'Right Nostril (NG)', 0.48, 0.228),
      _AnatomicalSite('l_nostril_ng', 'Left Nostril (NG)', 0.52, 0.228),
      _AnatomicalSite('mouth_og', 'Mouth (OG)', 0.50, 0.262),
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
      _AnatomicalSite('r_4ics', 'Right 4th ICS', 0.39, 0.415),
      _AnatomicalSite('l_4ics', 'Left 4th ICS', 0.61, 0.415),
      _AnatomicalSite('r_axillary', 'Right Mid-Axillary', 0.365, 0.45),
      _AnatomicalSite('l_axillary', 'Left Mid-Axillary', 0.635, 0.45),
      _AnatomicalSite('subcostal', 'Epigastric / Drain', 0.50, 0.475),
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
      _AnatomicalSite('r_hand', 'Right Hand', 0.22, 0.44),
      _AnatomicalSite('l_hand', 'Left Hand', 0.78, 0.44),
      _AnatomicalSite('r_forearm', 'Right Forearm', 0.27, 0.42),
      _AnatomicalSite('l_forearm', 'Left Forearm', 0.73, 0.42),
      _AnatomicalSite('r_foot', 'Right Foot', 0.37, 0.855),
      _AnatomicalSite('l_foot', 'Left Foot', 0.63, 0.855),
      _AnatomicalSite('r_leg', 'Right Leg', 0.40, 0.78),
      _AnatomicalSite('l_leg', 'Left Leg', 0.60, 0.78),
      _AnatomicalSite('scalp', 'Scalp Vein', 0.44, 0.145),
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
      _AnatomicalSite('ett_oral', 'Mouth (Oral ETT)', 0.50, 0.262),
      _AnatomicalSite('ett_r_nasal', 'Right Nostril (Nasal ETT)', 0.48, 0.228),
      _AnatomicalSite('ett_l_nasal', 'Left Nostril (Nasal ETT)', 0.52, 0.228),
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
      _AnatomicalSite('urethral', 'Urethral', 0.50, 0.665),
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
      _AnatomicalSite('po_r_hand', 'Right Hand (Pre-ductal)', 0.22, 0.44),
      _AnatomicalSite('po_l_hand', 'Left Hand', 0.78, 0.44),
      _AnatomicalSite('po_r_foot', 'Right Foot (Post-ductal)', 0.37, 0.855),
      _AnatomicalSite('po_l_foot', 'Left Foot', 0.63, 0.855),
      _AnatomicalSite('ecg_chest', 'Chest ECG Leads', 0.50, 0.40),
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
      _AnatomicalSite('other_r_chest', 'Right Chest', 0.42, 0.41),
      _AnatomicalSite('other_l_chest', 'Left Chest', 0.58, 0.41),
      _AnatomicalSite('other_abdomen', 'Abdomen', 0.50, 0.50),
      _AnatomicalSite('other_r_arm', 'Right Arm', 0.26, 0.42),
      _AnatomicalSite('other_l_arm', 'Left Arm', 0.74, 0.42),
      _AnatomicalSite('other_r_leg', 'Right Leg', 0.40, 0.78),
      _AnatomicalSite('other_l_leg', 'Left Leg', 0.60, 0.78),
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
            height: 290,
            width: double.infinity,
            child: LayoutBuilder(builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;

              // Split saved markers cleanly into left/right callout stacks.
              final leftLabels = <Map<String, dynamic>>[];
              final rightLabels = <Map<String, dynamic>>[];
              for (final rec in items) {
                final s = _findSiteForRecord(rec);
                if (s == null) continue;
                if (s.x <= 0.5) {
                  leftLabels.add(rec);
                } else {
                  rightLabels.add(rec);
                }
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Vector baby silhouette + leader lines
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BabyAnatomyPainter(
                        isDark: MC.isDark(context),
                        accent: MC.accentOf(context),
                      ),
                    ),
                  ),
                  // Subtle R / L anatomical orientation markers
                  Positioned(
                    left: w * 0.19,
                    top: 6,
                    child: Text(
                      'R',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: MC.mutedOf(context),
                      ),
                    ),
                  ),
                  Positioned(
                    right: w * 0.19,
                    top: 6,
                    child: Text(
                      'L',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: MC.mutedOf(context),
                      ),
                    ),
                  ),
                  // Available selectable site dots while adding/editing
                  if (_formOpen)
                    for (final site in _activeSpec.sites)
                      Positioned(
                        left: w * site.x - 11,
                        top: h * site.y - 11,
                        child: GestureDetector(
                          onTap: () => _selectSite(site),
                          child: Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: site.key == _selectedSiteKey
                                  ? _activeSpec.color.withValues(alpha: 0.28)
                                  : Colors.white.withValues(alpha: 0.72),
                              border: Border.all(
                                color: _activeSpec.color,
                                width: site.key == _selectedSiteKey ? 2.4 : 1.2,
                              ),
                            ),
                            child: Container(
                              width: site.key == _selectedSiteKey ? 10 : 6,
                              height: site.key == _selectedSiteKey ? 10 : 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _activeSpec.color,
                              ),
                            ),
                          ),
                        ),
                      ),
                  // Saved connection pins (colored dots directly on the body)
                  for (final rec in items)
                    Builder(builder: (_) {
                      final site = _findSiteForRecord(rec);
                      if (site == null) return const SizedBox.shrink();
                      final spec = _specForType((rec['type'] ?? '').toString());
                      return Positioned(
                        left: w * site.x - 7,
                        top: h * site.y - 7,
                        child: Tooltip(
                          message:
                              '${spec.shortLabel} · ${site.label}${(rec['size'] ?? '').toString().isNotEmpty ? ' · ${rec['size']}' : ''}',
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: spec.color,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: spec.color.withValues(alpha: 0.45),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  // Compact callout chips on Left margin (baby RIGHT side)
                  for (var idx = 0; idx < leftLabels.length && idx < 4; idx++)
                    Positioned(
                      left: 2,
                      top: 26 + idx * 62.0,
                      child: _calloutChip(leftLabels[idx], maxWidth: w * 0.27),
                    ),
                  // Compact callout chips on Right margin (baby LEFT side)
                  for (var idx = 0; idx < rightLabels.length && idx < 4; idx++)
                    Positioned(
                      right: 2,
                      top: 26 + idx * 62.0,
                      child: _calloutChip(rightLabels[idx], maxWidth: w * 0.27),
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

  Widget _calloutChip(Map<String, dynamic> rec, {required double maxWidth}) {
    final spec = _specForType((rec['type'] ?? '').toString());
    final loc = (rec['location'] ?? '').toString().trim();
    final size = (rec['size'] ?? '').toString().trim();
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: spec.color.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            spec.shortLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: spec.color,
            ),
          ),
          if (loc.isNotEmpty)
            Text(
              loc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5, color: MC.textOf(context)),
            ),
          if (size.isNotEmpty)
            Text(
              size,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8, color: MC.mutedOf(context)),
            ),
        ],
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

/// Symmetrical supine newborn silhouette inside a pastel incubator crib.
/// Pure vector rendering guarantees exact pin coordinates across every screen.
class _BabyAnatomyPainter extends CustomPainter {
  final bool isDark;
  final Color accent;

  _BabyAnatomyPainter({required this.isDark, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    final cribRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.25, h * 0.03, w * 0.75, h * 0.96),
      const Radius.circular(24),
    );
    canvas.drawRRect(
      cribRect,
      Paint()
        ..color = isDark ? const Color(0xFF172B3A) : const Color(0xFFFFFFFF),
    );
    canvas.drawRRect(
      cribRect,
      Paint()
        ..color = isDark ? const Color(0xFF2B465E) : const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final skinPaint = Paint()
      ..color = isDark ? const Color(0xFFD7A98C) : const Color(0xFFF6CBB0);
    final outlinePaint = Paint()
      ..color = isDark ? const Color(0xFF8C624A) : const Color(0xFFC99272)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Legs (bent outward gently)
    final rLeg = Path()
      ..moveTo(cx - w * 0.065, h * 0.65)
      ..quadraticBezierTo(cx - w * 0.14, h * 0.73, cx - w * 0.125, h * 0.84)
      ..lineTo(cx - w * 0.065, h * 0.83)
      ..quadraticBezierTo(cx - w * 0.075, h * 0.74, cx - w * 0.02, h * 0.66)
      ..close();
    final lLeg = Path()
      ..moveTo(cx + w * 0.065, h * 0.65)
      ..quadraticBezierTo(cx + w * 0.14, h * 0.73, cx + w * 0.125, h * 0.84)
      ..lineTo(cx + w * 0.065, h * 0.83)
      ..quadraticBezierTo(cx + w * 0.075, h * 0.74, cx + w * 0.02, h * 0.66)
      ..close();
    canvas.drawPath(rLeg, skinPaint);
    canvas.drawPath(rLeg, outlinePaint);
    canvas.drawPath(lLeg, skinPaint);
    canvas.drawPath(lLeg, outlinePaint);

    // Feet
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.37, h * 0.855), width: w * 0.07, height: h * 0.055),
      skinPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.37, h * 0.855), width: w * 0.07, height: h * 0.055),
      outlinePaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.63, h * 0.855), width: w * 0.07, height: h * 0.055),
      skinPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.63, h * 0.855), width: w * 0.07, height: h * 0.055),
      outlinePaint,
    );

    // Arms (symmetrical relaxed posture)
    final rArm = Path()
      ..moveTo(cx - w * 0.10, h * 0.35)
      ..quadraticBezierTo(cx - w * 0.23, h * 0.36, cx - w * 0.265, h * 0.435)
      ..lineTo(cx - w * 0.225, h * 0.46)
      ..quadraticBezierTo(cx - w * 0.17, h * 0.40, cx - w * 0.095, h * 0.42)
      ..close();
    final lArm = Path()
      ..moveTo(cx + w * 0.10, h * 0.35)
      ..quadraticBezierTo(cx + w * 0.23, h * 0.36, cx + w * 0.265, h * 0.435)
      ..lineTo(cx + w * 0.225, h * 0.46)
      ..quadraticBezierTo(cx + w * 0.17, h * 0.40, cx + w * 0.095, h * 0.42)
      ..close();
    canvas.drawPath(rArm, skinPaint);
    canvas.drawPath(rArm, outlinePaint);
    canvas.drawPath(lArm, skinPaint);
    canvas.drawPath(lArm, outlinePaint);

    // Hands
    canvas.drawCircle(Offset(w * 0.22, h * 0.44), w * 0.032, skinPaint);
    canvas.drawCircle(Offset(w * 0.22, h * 0.44), w * 0.032, outlinePaint);
    canvas.drawCircle(Offset(w * 0.78, h * 0.44), w * 0.032, skinPaint);
    canvas.drawCircle(Offset(w * 0.78, h * 0.44), w * 0.032, outlinePaint);

    // Torso
    final torsoRect = RRect.fromRectAndCorners(
      Rect.fromCenter(center: Offset(cx, h * 0.49), width: w * 0.24, height: h * 0.33),
      topLeft: const Radius.circular(32),
      topRight: const Radius.circular(32),
      bottomLeft: const Radius.circular(24),
      bottomRight: const Radius.circular(24),
    );
    canvas.drawRRect(torsoRect, skinPaint);
    canvas.drawRRect(torsoRect, outlinePaint);

    // Neck
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, h * 0.31), width: w * 0.11, height: h * 0.065),
        const Radius.circular(10),
      ),
      skinPaint,
    );

    // Ears
    canvas.drawCircle(Offset(cx - w * 0.10, h * 0.22), w * 0.022, skinPaint);
    canvas.drawCircle(Offset(cx - w * 0.10, h * 0.22), w * 0.022, outlinePaint);
    canvas.drawCircle(Offset(cx + w * 0.10, h * 0.22), w * 0.022, skinPaint);
    canvas.drawCircle(Offset(cx + w * 0.10, h * 0.22), w * 0.022, outlinePaint);

    // Head
    final headRect = Rect.fromCenter(
      center: Offset(cx, h * 0.205),
      width: w * 0.195,
      height: h * 0.19,
    );
    canvas.drawOval(headRect, skinPaint);
    canvas.drawOval(headRect, outlinePaint);

    // Gentle hair tuft
    final hairPaint = Paint()
      ..color = isDark ? const Color(0xFF5D4037) : const Color(0xFF8D6E63)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, h * 0.125), width: w * 0.07, height: h * 0.03),
      3.4,
      2.4,
      false,
      hairPaint,
    );

    // Closed peaceful eyes, nose & smile
    final facePaint = Paint()
      ..color = isDark ? const Color(0xFF4E342E) : const Color(0xFF795548)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx - w * 0.036, h * 0.20), width: w * 0.032, height: h * 0.016),
      0.15,
      2.8,
      false,
      facePaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + w * 0.036, h * 0.20), width: w * 0.032, height: h * 0.016),
      0.15,
      2.8,
      false,
      facePaint,
    );
    canvas.drawCircle(Offset(cx - w * 0.012, h * 0.228), 1.3, facePaint);
    canvas.drawCircle(Offset(cx + w * 0.012, h * 0.228), 1.3, facePaint);
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, h * 0.252), width: w * 0.04, height: h * 0.022),
      0.2,
      2.7,
      false,
      facePaint,
    );

    // Soft ribcage guide arcs on chest
    final ribPaint = Paint()
      ..color = outlinePaint.color.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(cx, h * 0.37), Offset(cx, h * 0.45), ribPaint);
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx - w * 0.055, h * 0.405), width: w * 0.09, height: h * 0.05),
      1.6,
      2.2,
      false,
      ribPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + w * 0.055, h * 0.405), width: w * 0.09, height: h * 0.05),
      -0.7,
      2.2,
      false,
      ribPaint,
    );

    // Umbilical stump mark
    canvas.drawCircle(
      Offset(cx, h * 0.535),
      w * 0.018,
      Paint()..color = outlinePaint.color.withValues(alpha: 0.45),
    );

    // Clean white newborn diaper
    final diaper = Path()
      ..moveTo(cx - w * 0.125, h * 0.565)
      ..lineTo(cx + w * 0.125, h * 0.565)
      ..quadraticBezierTo(cx + w * 0.12, h * 0.67, cx + w * 0.035, h * 0.685)
      ..lineTo(cx - w * 0.035, h * 0.685)
      ..quadraticBezierTo(cx - w * 0.12, h * 0.67, cx - w * 0.125, h * 0.565)
      ..close();
    canvas.drawPath(
      diaper,
      Paint()..color = isDark ? const Color(0xFFCBD5E1) : const Color(0xFFFFFFFF),
    );
    canvas.drawPath(
      diaper,
      Paint()
        ..color = isDark ? const Color(0xFF64748B) : const Color(0xFFCBD5E1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Cute soft accent stripe across diaper waistband
    canvas.drawLine(
      Offset(cx - w * 0.12, h * 0.578),
      Offset(cx + w * 0.12, h * 0.578),
      Paint()
        ..color = accent.withValues(alpha: 0.35)
        ..strokeWidth = 3.0,
    );
  }

  @override
  bool shouldRepaint(covariant _BabyAnatomyPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.accent != accent;
}
