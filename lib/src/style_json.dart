import 'dart:math';

import 'package:animated_styled_widget/src/style_motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_class_parser/flutter_class_parser.dart';
import 'package:morphable_shape/morphable_shape.dart';

/// How the values of a property are saved as JSON.
///
/// This only has names for the functions in [saveJson] and [readJson]: an app
/// contains everything that a constant refers to. So one that never saves or
/// reads a style doesn't contain any of them.
enum JsonKind {
  size,
  number,
  insets,
  alignment,
  color,
  gradient,
  image,
  shape,
  side,
  shadows,
  clip,
  offset,
  textStyle,
  textAlign,
  mouseCursor,
  motion,
  painter,
}

/// The [value] as something that can be encoded as JSON, or null if it can't be
/// saved.
Object? saveJson(JsonKind kind, Object value) => switch (kind) {
      JsonKind.size || JsonKind.number => _saveNumber(value as double),
      JsonKind.insets => _saveInsets(value as EdgeInsetsGeometry),
      JsonKind.alignment => (value as AlignmentGeometry).toJson(),
      JsonKind.color => (value as Color).toJson(),
      JsonKind.gradient => _saveGradient(value as Gradient),
      JsonKind.image => _saveImage(value as DecorationImage),
      JsonKind.shape => _saveShape(value as ShapeBorder),
      JsonKind.side => _saveSide(value as BorderSide),
      JsonKind.shadows => _saveShadows(value as List<BoxShadow>),
      JsonKind.clip => (value as Clip).name,
      JsonKind.offset => (value as Offset).toJson(),
      JsonKind.textStyle => _saveText(value as TextStyle),
      JsonKind.textAlign => (value as TextAlign).name,
      JsonKind.mouseCursor => _saveCursor(value as MouseCursor),
      JsonKind.motion => _saveMotion(value as StyleMotion),
      JsonKind.painter => leaveOut('the painter', value),
    };

/// The value that was saved as [json], or null if it isn't one.
///
/// What can't be read counts as missing, so that one mistake doesn't keep the
/// rest of a style from loading.
Object? readJson(JsonKind kind, Object json) {
  final saved = _withoutMistakes(json);
  return switch (kind) {
    JsonKind.size => _readSize(saved),
    JsonKind.number => readNumber(saved),
    JsonKind.insets => _readInsets(saved),
    JsonKind.alignment =>
      saved is String ? parseAlignmentGeometry(saved) : null,
    JsonKind.color => saved is String ? parseColor(saved) : null,
    JsonKind.gradient => saved is Map ? parseGradient(saved) : null,
    JsonKind.image => saved is Map ? parseDecorationImage(saved) : null,
    JsonKind.shape => _readShape(saved),
    JsonKind.side => _readSide(saved),
    JsonKind.shadows => _readShadows(saved),
    JsonKind.clip => saved is String ? parseClip(saved) : null,
    JsonKind.offset => saved is Map ? parseOffset(saved) : null,
    JsonKind.textStyle => _readText(saved),
    JsonKind.textAlign => saved is String ? parseTextAlign(saved) : null,
    JsonKind.mouseCursor => _readCursor(saved),
    JsonKind.motion => _readMotion(saved),
    JsonKind.painter => null,
  };
}

/// The [saved] value without the numbers in it that nothing can have, such as a
/// negative width of a border. Flutter would only notice them while it draws.
Object _withoutMistakes(Object saved, [Object? name]) {
  const neverNegative = {
    'width', 'fontSize', 'blurRadius', 'radius', 'focalRadius', //
  };
  bool isPossible(Object? name, Object? value) {
    // A font can have any name, also "Infinity".
    if ('$name'.startsWith('fontFamily')) return true;
    final number = value is String ? double.tryParse(value) : value;
    return number is! num ||
        number.isFinite && (number >= 0 || !neverNegative.contains(name));
  }

  switch (saved) {
    case Map():
      final result = {
        for (final MapEntry(key: name, :Object? value) in saved.entries)
          if (value != null && isPossible(name, value))
            name: _withoutMistakes(value, name),
      };
      // The angles of a gradient, of which the second one is larger.
      if (result case {'startAngle': final start, 'endAngle': final end}
          when (readNumber(start) ?? 0) >= (readNumber(end) ?? 2 * pi)) {
        result
          ..remove('startAngle')
          ..remove('endAngle');
      }
      return result;
    case List():
      return [
        for (final Object? value in saved)
          if (isPossible(name, value))
            value == null ? null : _withoutMistakes(value, name),
      ];
    default:
      return saved;
  }
}

/// Tells whoever writes the app what is missing in a saved style or in saved
/// keyframes, once.
Null leaveOut(String what, [Object? value]) {
  assert(() {
    final reason = value == null ? '' : ', a ${value.runtimeType}';
    if (_leftOut.add('$what$reason')) {
      debugPrint("toJson can't save $what$reason. It is left out.");
    }
    return true;
  }());
}

final _leftOut = <String>{};

/// JSON has no infinity, so it is saved as text.
Object _saveNumber(double value) => value.isFinite ? value : '$value';

/// Only a size can be infinite.
double? _readSize(Object saved) =>
    switch (saved is String ? double.tryParse(saved) : saved) {
      final num size when size >= 0 => size.toDouble(),
      _ => null,
    };

double? readNumber(Object saved) =>
    switch (saved is String ? double.tryParse(saved) : saved) {
      final num number when number.isFinite => number.toDouble(),
      _ => null,
    };

Object? _saveInsets(EdgeInsetsGeometry insets) => switch (insets) {
      EdgeInsets() => insets.toJson(),
      EdgeInsetsDirectional(:final start, :final top, :final end) => {
          'start': start,
          'top': top,
          'end': end,
          'bottom': insets.bottom,
        },
      // A sum of both kinds.
      _ => insets.resolve(TextDirection.ltr).toJson(),
    };

EdgeInsetsGeometry? _readInsets(Object saved) {
  if (saved is! Map) return null;
  // Neither a margin nor a padding can be negative.
  double side(String name) =>
      max(0, readNumber((saved[name] as Object?) ?? 0) ?? 0);
  return saved.containsKey('start') || saved.containsKey('end')
      ? EdgeInsetsDirectional.fromSTEB(
          side('start'), side('top'), side('end'), side('bottom'))
      : EdgeInsets.fromLTRB(
          side('left'), side('top'), side('right'), side('bottom'));
}

Object? _saveGradient(Gradient gradient) => switch (gradient.runtimeType) {
      const (LinearGradient) ||
      const (RadialGradient) ||
      const (SweepGradient) =>
        gradient.toJson(),
      _ => leaveOut('the gradient', gradient),
    };

Object? _saveImage(DecorationImage image) => image.image.toJson().isEmpty
    ? leaveOut('the image', image.image)
    : image.toJson();

Object? _saveShape(ShapeBorder shape) => switch (shape) {
      // This is only on the way from one shape to another one.
      MorphShapeBorder() => leaveOut('the shape', shape),
      MorphableShapeBorder() => shape.toJson(),
      Border() => shape.toJson(),
      BorderDirectional() => shape.toJson(),
      RoundedRectangleBorder(:final side, :final borderRadius) ||
      BeveledRectangleBorder(:final side, :final borderRadius) ||
      ContinuousRectangleBorder(:final side, :final borderRadius) =>
        {
          'type': switch (shape) {
            RoundedRectangleBorder() => 'RoundedRectangleBorder',
            BeveledRectangleBorder() => 'BeveledRectangleBorder',
            _ => 'ContinuousRectangleBorder',
          },
          'side': _saveSide(side),
          'borderRadius': borderRadius.toJson(),
        },
      StadiumBorder(:final side) => {
          'type': 'StadiumBorder',
          'side': _saveSide(side),
        },
      LinearBorder(:final side) => {
          'type': 'LinearBorder',
          'side': _saveSide(side),
          for (final (name, edge) in [
            ('start', shape.start), ('end', shape.end), //
            ('top', shape.top), ('bottom', shape.bottom),
          ])
            if (edge != null)
              name: {'size': edge.size, 'alignment': edge.alignment},
        },
      CircleBorder(:final side, :final eccentricity) => {
          'type': shape is OvalBorder ? 'OvalBorder' : 'CircleBorder',
          'side': _saveSide(side),
          'eccentricity': eccentricity,
        },
      StarBorder(:final side) => {
          'type': 'StarBorder',
          'side': _saveSide(side),
          'points': shape.points,
          'innerRadiusRatio': shape.innerRadiusRatio,
          'pointRounding': shape.pointRounding,
          'valleyRounding': shape.valleyRounding,
          'rotation': shape.rotation,
          'squash': shape.squash,
        },
      _ => leaveOut('the shape', shape),
    };

ShapeBorder? _readShape(Object saved) {
  if (saved is! Map) return null;
  final type = saved['type'];
  final side = switch (saved['side']) {
    final Object side => _readSide(side) ?? BorderSide.none,
    null => BorderSide.none,
  };
  final corners = saved['borderRadius'];
  BorderRadiusGeometry radius() =>
      (corners is Map ? parseBorderRadiusGeometry(corners) : null) ??
      BorderRadius.zero;
  double number(String name, double standard) =>
      readNumber((saved[name] as Object?) ?? standard) ?? standard;
  return switch (type) {
    'RoundedRectangleBorder' =>
      RoundedRectangleBorder(side: side, borderRadius: radius()),
    'BeveledRectangleBorder' =>
      BeveledRectangleBorder(side: side, borderRadius: radius()),
    'ContinuousRectangleBorder' =>
      ContinuousRectangleBorder(side: side, borderRadius: radius()),
    'StadiumBorder' => StadiumBorder(side: side),
    'CircleBorder' => CircleBorder(
        side: side, eccentricity: number('eccentricity', 0).clamp(0.0, 1.0)),
    'OvalBorder' => OvalBorder(
        side: side, eccentricity: number('eccentricity', 1).clamp(0.0, 1.0)),
    'LinearBorder' => LinearBorder(
        side: side,
        start: _readEdge(saved['start']),
        end: _readEdge(saved['end']),
        top: _readEdge(saved['top']),
        bottom: _readEdge(saved['bottom'])),
    'Border' || 'BorderDirectional' => parseBoxBorder(saved),
    'StarBorder' => _readStar(side, number),
    _ => parseMorphableShapeBorder(saved),
  };
}

LinearBorderEdge? _readEdge(Object? saved) => saved is Map
    ? LinearBorderEdge(
        size: (readNumber((saved['size'] as Object?) ?? 1) ?? 1).clamp(0, 1),
        alignment: readNumber((saved['alignment'] as Object?) ?? 0) ?? 0)
    : null;

StarBorder _readStar(BorderSide side, double Function(String, double) number) {
  double share(String name, double standard, {double most = 1}) =>
      number(name, standard).clamp(0.0, most);
  final rounding = share('pointRounding', 0);
  return StarBorder(
    side: side,
    points: number('points', 5).clamp(2, 1000),
    innerRadiusRatio: share('innerRadiusRatio', 0.4),
    pointRounding: rounding,
    // Both of them together can only be 1.
    valleyRounding: share('valleyRounding', 0, most: 1 - rounding),
    rotation: number('rotation', 0),
    squash: share('squash', 0),
  );
}

Object _saveSide(BorderSide side) =>
    side is DynamicBorderSide ? side.toJson() : side.toJson();

BorderSide? _readSide(Object saved) {
  if (saved is! Map) return null;
  const more = ['gradient', 'begin', 'end', 'shift', 'strokeCap', 'strokeJoin'];
  return more.any(saved.containsKey)
      ? DynamicBorderSide.fromJson(
          // Like in Flutter, a border is on the inside unless it says
          // otherwise.
          {'strokeAlign': BorderSide.strokeAlignInside, ...saved})
      : parseBorderSide(saved);
}

Object _saveShadows(List<BoxShadow> shadows) => [
      for (final shadow in shadows)
        shadow is ShapeShadow ? shadow.toJson() : shadow.toJson(),
    ];

List<BoxShadow>? _readShadows(Object saved) => saved is List
    ? [
        for (final shadow in saved.whereType<Map<dynamic, dynamic>>())
          shadow['gradient'] == null
              ? parseBoxShadow(shadow)!
              : parseShapeShadow(shadow)!,
      ]
    : null;

Object _saveText(TextStyle style) {
  if (style.foreground != null) leaveOut('the foreground of the textStyle');
  if (style.background != null) leaveOut('the background of the textStyle');
  if (style.locale != null) leaveOut('the locale of the textStyle');
  return style.toJson();
}

TextStyle? _readText(Object saved) {
  final style = saved is Map ? parseTextStyle(saved) : null;
  if (style == null) return null;
  final fontStyle = (saved as Map)['fontStyle'];
  return TextStyle(
    inherit: style.inherit,
    color: style.color,
    backgroundColor: style.backgroundColor,
    fontSize: style.fontSize,
    fontWeight: style.fontWeight,
    // The parser says that it is normal if there is none. But then it is up to
    // the text around the box.
    fontStyle: fontStyle is String ? parseFontStyle(fontStyle) : null,
    letterSpacing: style.letterSpacing,
    wordSpacing: style.wordSpacing,
    textBaseline: style.textBaseline,
    height: style.height,
    leadingDistribution: style.leadingDistribution,
    shadows: style.shadows,
    fontFeatures: style.fontFeatures,
    fontVariations: style.fontVariations,
    decoration: style.decoration,
    decorationColor: style.decorationColor,
    decorationStyle: style.decorationStyle,
    decorationThickness: style.decorationThickness,
    fontFamily: style.fontFamily,
    fontFamilyFallback: style.fontFamilyFallback,
    overflow: style.overflow,
  );
}

Object? _saveCursor(MouseCursor cursor) => switch (cursor) {
      MouseCursor.defer => 'defer',
      MouseCursor.uncontrolled => 'uncontrolled',
      SystemMouseCursor() => cursor.toJson(),
      _ => leaveOut('the mouseCursor', cursor),
    };

MouseCursor? _readCursor(Object saved) => switch (saved) {
      'defer' => MouseCursor.defer,
      'uncontrolled' => MouseCursor.uncontrolled,
      String() => parseSystemMouseCursor(saved),
      _ => null,
    };

Object _saveMotion(StyleMotion motion) => switch (motion) {
      SpringMotion(:final duration, :final bounce) => {
          'type': 'spring',
          'duration': saveDuration(duration),
          'bounce': bounce,
        },
      CurveMotion(:final duration, :final curve) => {
          'type': 'curve',
          'duration': saveDuration(duration),
          if (saveCurve(curve) case final saved?) 'curve': saved,
        },
    };

Object? saveCurve(Curve curve) => switch (curve.toJson()) {
      final name when name.isNotEmpty => name,
      _ when curve is Cubic => [curve.a, curve.b, curve.c, curve.d],
      _ => leaveOut('the curve', curve),
    };

Curve? readCurve(Object saved) => switch (saved) {
      String() => parseCurve(saved),
      [final num a, final num b, final num c, final num d] =>
        Cubic(a.toDouble(), b.toDouble(), c.toDouble(), d.toDouble()),
      _ => null,
    };

/// Durations are saved in milliseconds.
num saveDuration(Duration duration) {
  final Duration(:inMicroseconds, :inMilliseconds) = duration;
  return inMicroseconds % 1000 == 0 ? inMilliseconds : inMicroseconds / 1000;
}

Duration? readDuration(Object saved) {
  final milliseconds = readNumber(saved);
  return milliseconds == null || !milliseconds.isFinite
      ? null
      : Duration(microseconds: (max(0, milliseconds) * 1000).round());
}

StyleMotion? _readMotion(Object saved) {
  if (saved is! Map) return null;
  final duration = readDuration((saved['duration'] as Object?) ?? '');
  switch (saved['type']) {
    case 'spring':
      final bounce = readNumber((saved['bounce'] as Object?) ?? 0) ?? 0;
      return SpringMotion(
          duration: duration ?? const SpringMotion().duration,
          bounce: bounce.clamp(0.0, 0.99));
    case 'curve' when duration != null:
      return CurveMotion(duration,
          readCurve((saved['curve'] as Object?) ?? '') ?? Curves.ease);
    default:
      return null;
  }
}

/// Turns a style that was saved with version 0.5 into one of today. A newer one
/// stays as it is.
Map<dynamic, dynamic> upgradeStyleJson(Map<dynamic, dynamic> json) {
  final map = {...json};

  final isAll = RegExp(r'^\s*100(\.0*)?\s*%\s*$');
  for (final name in ['width', 'height']) {
    if (map[name] case final Object size) {
      // This was all the space that there is.
      map[name] = size is String && isAll.hasMatch(size)
          ? '${double.infinity}'
          : _pixels(name, size);
    }
  }

  T? take<T extends Object>(String name) {
    final value = map.remove(name);
    return value is T ? value : null;
  }

  if (take<String>('alignment') case final alignment?) {
    map['selfAlignment'] = alignment;
  }
  if (take<Map<dynamic, dynamic>>('shapeBorder') case final shape?) {
    if (_hasPercentage(shape)) {
      throw const FormatException('The shape of this style was saved with a '
          'percentage. Since version 1.0, a style only knows pixels.');
    }
    map['shape'] = shape;
  }
  if (take<Map<dynamic, dynamic>>('backgroundDecoration') case final fill?) {
    for (final name in ['color', 'gradient', 'image']) {
      if (fill[name] case final Object value) map[name] = value;
    }
  }
  if (take<Map<dynamic, dynamic>>('foregroundDecoration')
      case {'color': final Object color}) {
    map['overlayColor'] = color;
  }
  if (take<Map<dynamic, dynamic>>('backdropFilter')
      case {'sigmaX': final num blur}) {
    map['backdropBlur'] = blur;
  }
  if (take<List<dynamic>>('transform') case final operations?) {
    map.addAll(_upgradeTransform(operations));
  }
  if (map['textStyle'] case final Map<dynamic, dynamic> style) {
    map['textStyle'] = {
      ...style,
      for (final name in ['fontSize', 'letterSpacing', 'wordSpacing'])
        if (style[name] case final Object size) name: _pixels(name, size),
    };
  }
  if (take<bool>('visible') == false) {
    // It didn't take any space.
    map.addAll({'width': 0, 'height': 0, 'margin': null, 'opacity': 0});
  }
  return map;
}

/// A rotation around another axis, or a scale of only one direction, is left
/// out.
Map<String, dynamic> _upgradeTransform(List<dynamic> operations) {
  double scale = 1, angle = 0;
  Offset offset = Offset.zero;
  // Each of them happens in what the ones before have made of the box.
  for (final operation in operations.whereType<Map<dynamic, dynamic>>()) {
    final x = _pixelsOrZero('translateX', operation['translateX']);
    final y = _pixelsOrZero('translateY', operation['translateY']);
    offset += Offset(
            x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle)) *
        scale;
    if (operation['rotationZ'] case final num turn) angle += turn;
    if (operation['scaleX'] case final num x
        when (operation['scaleY'] ?? x) == x) {
      scale *= x;
    }
  }
  return {
    if (scale != 1) 'scale': scale,
    if (angle != 0) 'turns': angle / (2 * pi),
    if (offset != Offset.zero) 'offset': offset.toJson(),
  };
}

/// Sizes had a unit, such as "12.0px" or "50.0%". They could also be a sum, or
/// the smaller or larger one of two others.
///
/// What was no size then isn't one now.
Object _pixels(String name, Object saved) {
  double pixels(Object? size) => _pixelsOrZero(name, size);
  switch (saved) {
    case num():
      return saved.toDouble();
    case List():
      return saved.fold<double>(0, (sum, size) => sum + pixels(size));
    case {'method': 'min'}:
      return min(pixels(saved['value1']), pixels(saved['value2']));
    case {'method': 'max'}:
      return max(pixels(saved['value1']), pixels(saved['value2']));
    case String():
      final match =
          RegExp(r'^\s*(\S*?)\s*(px|%|vw|vh|vmin|vmax)?\s*$').firstMatch(saved);
      final value = double.tryParse(match?[1] ?? '');
      if (value == null) return saved;
      if (match![2] == null || match[2] == 'px') return value;
      throw FormatException('The $name of this style was saved as $saved. '
          'Since version 1.0, a style only knows pixels.');
    default:
      return saved;
  }
}

double _pixelsOrZero(String name, Object? saved) =>
    switch (saved == null ? null : _pixels(name, saved)) {
      final double size => size,
      _ => 0,
    };

bool _hasPercentage(Object? saved) => switch (saved) {
      String() => saved.trimRight().endsWith('%'),
      List() => saved.any(_hasPercentage),
      Map() => saved.values.any(_hasPercentage),
      _ => false,
    };
