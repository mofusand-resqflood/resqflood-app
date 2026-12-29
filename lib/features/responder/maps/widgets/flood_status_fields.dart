// ResQFlood | First Responder | Maps: flood status fields (RQF-341)
//
// Used by the road report screen and the road details sheet.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../models/road_status.dart';

class FloodStatusFields extends StatefulWidget {
  const FloodStatusFields({
    super.key,
    this.initial = const FloodRoadInfo(),
    this.suggestedPassability,
    this.showDepthTier = true,
    required this.onChanged,
  });

  final FloodRoadInfo initial;

  /// Shown as chosen until the responder picks a passability.
  final PassabilityTier? suggestedPassability;

  /// False when the screen already asks for the water level.
  final bool showDepthTier;
  final ValueChanged<FloodRoadInfo> onChanged;

  @override
  State<FloodStatusFields> createState() => _FloodStatusFieldsState();
}

class _FloodStatusFieldsState extends State<FloodStatusFields> {
  late FloodType? _type = widget.initial.floodType;
  late PassabilityTier? _passability = widget.initial.passability;
  late WaterTrend? _trend = widget.initial.trend;
  late DepthTier? _depth = widget.initial.depthTier;
  late FloodStage _stage = widget.initial.stage;
  late RoadCategory? _category = widget.initial.category;

  late final _depthCm = _controller(widget.initial.depthCm);
  late final _route = _controller(widget.initial.routeNumber);
  late final _km = _controller(widget.initial.sectionKm);
  late final _district = _controller(widget.initial.district);
  late final _length = _controller(widget.initial.floodedLengthM);
  late final _detour = _controller(widget.initial.detourNote);

  static TextEditingController _controller(Object? value) =>
      TextEditingController(text: '${value ?? ''}');

  @override
  void dispose() {
    for (final controller in [
      _depthCm,
      _route,
      _km,
      _district,
      _length,
      _detour,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String? _text(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  void _changed([VoidCallback? change]) {
    setState(() => change?.call());
    widget.onChanged(
      FloodRoadInfo(
        floodType: _type,
        passability: _passability,
        trend: _trend,
        depthTier: _depth,
        depthCm: int.tryParse(_depthCm.text),
        category: _category,
        routeNumber: _text(_route),
        sectionKm: _text(_km),
        district: _text(_district),
        floodedLengthM: int.tryParse(_length.text),
        detourNote: _text(_detour),
        stage: _stage,
      ),
    );
  }

  Widget _chips<T>(
    String title,
    List<T> options,
    T? value,
    String Function(T) labelOf,
    ValueChanged<T?> onSelected, {
    Color Function(T)? colorOf,
    bool canClear = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          Wrap(
            spacing: 8,
            children: [
              for (final option in options)
                ChoiceChip(
                  avatar: colorOf == null
                      ? null
                      : Icon(Icons.circle, size: 14, color: colorOf(option)),
                  label: Text(labelOf(option)),
                  selected: option == value,
                  showCheckmark: false,
                  onSelected: (on) => _changed(
                    () => onSelected(on || !canClear ? option : null),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required int maxLength,
    bool digits = false,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: digits ? TextInputType.number : null,
        inputFormatters: [if (digits) FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => _changed(),
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _chips<PassabilityTier>(
          'Who can still pass',
          PassabilityTier.values,
          _passability ?? widget.suggestedPassability,
          (v) => v.label,
          (v) => _passability = v,
          colorOf: (v) => v.color,
        ),
        _chips<FloodType>(
          'Flood type',
          FloodType.values,
          _type,
          (v) => v.label,
          (v) => _type = v,
        ),
        if (widget.showDepthTier)
          _chips<DepthTier>(
            'Water depth',
            DepthTier.values,
            _depth,
            (v) => v.label,
            (v) => _depth = v,
          ),
        _field(_depthCm, 'Water depth in cm', maxLength: 3, digits: true),
        _chips<WaterTrend>(
          'Water trend',
          WaterTrend.values,
          _trend,
          (v) => v.label,
          (v) => _trend = v,
        ),
        _chips<FloodStage>(
          'Stage',
          FloodStage.values,
          _stage,
          (v) => v.label,
          (v) => _stage = v ?? _stage,
          canClear: false,
        ),
        _chips<RoadCategory>(
          'Road category',
          RoadCategory.values,
          _category,
          (v) => v.label,
          (v) => _category = v,
        ),
        _field(_route, 'Route number (e.g. FT 001, J 46)', maxLength: 20),
        _field(_km, 'Section / KM', maxLength: 80),
        _field(_district, 'District', maxLength: 80),
        _field(_length, 'Flooded length in metres', maxLength: 5, digits: true),
        _field(_detour, 'Detour', maxLength: 500, maxLines: 2),
      ],
    );
  }
}
