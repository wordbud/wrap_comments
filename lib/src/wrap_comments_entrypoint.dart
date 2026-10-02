import 'dart:io';

import 'package:yaml/yaml.dart';

//----------------------------
// CONSTANTS

const defaultMaxWidth = 80;

// Directory names never entered below the root. `exclude_dirs` in the
// configuration can add to these, never remove them.
const defaultSkipDirs = {'.git', '.dart_tool', 'build'};

// The optional configuration file, read from the root directory or the nearest
// ancestor that has one.
const configFileName = 'wrap_comments.yaml';

//----------------------------
// CONFIGURATION

/// What a run leaves alone, from [configFileName]:
///
/// ```yaml
/// # Directory names never entered below the root, besides .git, .dart_tool
/// # and build.
/// exclude_dirs:
///   - .cache
/// # A file whose first line starts with any of these is left untouched.
/// skip_files_starting_with:
///   - '// GENERATED FILE - DO NOT EDIT'
/// ```
class WrapConfig {
  const WrapConfig({
    this.skipDirs = defaultSkipDirs,
    this.skipFilesStartingWith = const [],
  });

  /// Directory names never entered below the root.
  final Set<String> skipDirs;

  /// First-line prefixes that mark a file to leave untouched.
  final List<String> skipFilesStartingWith;

  /// The configuration for a run under [root]: from the [configFileName] in
  /// [root] or its nearest ancestor, or the defaults when there is none.
  ///
  /// Throws a [FormatException] when the file is not valid configuration.
  static WrapConfig load(Directory root) {
    final file = _findConfigFile(root.absolute);
    if (file == null) return const WrapConfig();

    final yaml = loadYaml(file.readAsStringSync(), sourceUrl: file.uri);
    if (yaml != null && yaml is! YamlMap) {
      throw FormatException('${file.path} must be a map of settings.');
    }
    return WrapConfig(
      skipDirs: {
        ...defaultSkipDirs,
        ..._stringList(yaml, 'exclude_dirs', file),
      },
      skipFilesStartingWith: _stringList(
        yaml,
        'skip_files_starting_with',
        file,
      ),
    );
  }

  static File? _findConfigFile(Directory dir) {
    while (true) {
      final file = File('${dir.path}${Platform.pathSeparator}$configFileName');
      if (file.existsSync()) return file;
      final parent = dir.parent;
      if (parent.path == dir.path) return null;
      dir = parent;
    }
  }

  static List<String> _stringList(Object? yaml, String key, File file) {
    final value = yaml is YamlMap ? yaml[key] : null;
    if (value == null) return const [];
    if (value is YamlList && value.every((v) => v is String)) {
      return value.cast<String>().toList();
    }
    throw FormatException('$key in ${file.path} must be a list of strings.');
  }
}

//----------------------------
// PUBLIC METHODS

void entrypoint(List<String> args) {
  var root = '.';
  var maxWidth = defaultMaxWidth;

  for (final arg in args) {
    if (arg.startsWith('--max-width=')) {
      final value = arg.substring('--max-width='.length);
      maxWidth = int.tryParse(value) ?? defaultMaxWidth;
    } else {
      root = arg;
    }
  }

  stdout.writeln('Wrapping comments under "$root" (maxWidth=$maxWidth)…');

  final rootDir = Directory(root);
  if (!rootDir.existsSync()) {
    stderr.writeln('Directory "$root" does not exist.');
    exit(1);
  }

  final WrapConfig config;
  try {
    config = WrapConfig.load(rootDir);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exit(1);
  }

  var processedFiles = 0;
  var changedFiles = 0;
  for (final file in _dartFiles(rootDir, config.skipDirs)) {
    if (_processFile(file, maxWidth, config.skipFilesStartingWith)) {
      changedFiles++;
    }
    processedFiles++;
  }

  stdout.writeln(
    'Done. Processed $processedFiles Dart file(s); changed $changedFiles.',
  );
}

//----------------------------
// PRIVATE METHODS

/// The Dart files under [dir], never entering a directory named in
/// [skipDirs]. Only names below [dir] count, so a root that itself sits inside
/// such a directory is still walked.
Iterable<File> _dartFiles(Directory dir, Set<String> skipDirs) sync* {
  for (final entity in dir.listSync(followLinks: false)) {
    final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (entity is Directory) {
      if (skipDirs.contains(name)) continue;
      yield* _dartFiles(entity, skipDirs);
    } else if (entity is File && name.endsWith('.dart')) {
      yield entity;
    }
  }
}

/// Returns true if the file was changed, false if not. A file whose first line
/// starts with one of [skipPrefixes] is never changed.
bool _processFile(File file, int maxWidth, List<String> skipPrefixes) {
  final original = file.readAsLinesSync();
  if (original.isNotEmpty && skipPrefixes.any(original.first.startsWith)) {
    return false;
  }
  final result = <String>[];

  var i = 0;
  while (i < original.length) {
    final line = original[i];
    final trimmed = line.trimLeft();

    // Full-line line comments: // or /// as the first non-space chars.
    if (trimmed.startsWith('//')) {
      final indentLength = line.length - trimmed.length;
      final indent = line.substring(0, indentLength);
      final isDoc = trimmed.startsWith('///');
      final marker = isDoc ? '///' : '//';

      final blockLines = <String>[];
      var j = i;
      while (j < original.length) {
        final l = original[j];
        final tl = l.trimLeft();
        final indentLen2 = l.length - tl.length;
        final indent2 = l.substring(0, indentLen2);

        // Same indent and same marker (// vs ///)
        if (indent2 != indent) break;
        if (!tl.startsWith(marker)) break;

        blockLines.add(l);
        j++;
      }

      result.addAll(
        _wrapLineCommentBlock(blockLines, indent, marker, maxWidth),
      );
      i = j;
    }
    // Full-line block comments starting with /* or /**.
    else if (trimmed.startsWith('/*')) {
      final indentLength = line.length - trimmed.length;
      final indent = line.substring(0, indentLength);
      final isDocBlock = trimmed.startsWith('/**');

      final blockLines = <String>[];
      var j = i;
      var foundEnd = false;

      while (j < original.length) {
        final l = original[j];
        blockLines.add(l);
        if (l.contains('*/')) {
          foundEnd = true;
          j++;
          break;
        }
        j++;
      }

      // If no closing */ found, we just treat until EOF as part of the block.
      if (!foundEnd) {
        // nothing extra to do; blockLines already has rest of file
      }

      result.addAll(
        _wrapBlockComment(blockLines, indent, isDocBlock, maxWidth),
      );
      i = j;
    } else {
      result.add(line);
      i++;
    }
  }

  if (!_listsEqual(original, result)) {
    file.writeAsStringSync('${result.join('\n')}\n');
    return true;
  }
  return false;
}

/// Wraps full-line // / /// comments, but:
/// - Does NOT recombine multiple lines into one.
/// - Leaves any line <= maxWidth exactly as-is.
List<String> _wrapLineCommentBlock(
  List<String> rawLines,
  String indent,
  String marker,
  int maxWidth,
) {
  final result = <String>[];

  for (final raw in rawLines) {
    // If already within limit, keep exactly as-is.
    if (raw.length <= maxWidth) {
      result.add(raw);
      continue;
    }

    // Parse this single comment line and rewrap it by itself.
    final trimmedLeft = raw.trimLeft();
    final indentLength = raw.length - trimmedLeft.length;
    final indent2 = raw.substring(0, indentLength);

    // Safety: if indent changed somehow, just keep original.
    if (indent2 != indent || !trimmedLeft.startsWith(marker)) {
      result.add(raw);
      continue;
    }

    final contentStart = indent.length + marker.length;
    var content = raw.length > contentStart ? raw.substring(contentStart) : '';
    if (content.startsWith(' ')) {
      content = content.substring(1);
    }

    // Blank or whitespace-only: keep as-is
    if (content.trim().isEmpty) {
      result.add(raw);
      continue;
    }

    final prefix = '$indent$marker ';
    final innerWidth = maxWidth - prefix.length;
    if (innerWidth <= 0) {
      // Degenerate; just keep original.
      result.add(raw);
      continue;
    }

    result.addAll(_wrapText(content.trim(), prefix, innerWidth));
  }

  return result;
}

/// Wraps block comments, but:
/// - If ALL lines are already <= maxWidth, returns them unchanged.
/// - When wrapping, handles each original line independently, not recombined.
List<String> _wrapBlockComment(
  List<String> rawLines,
  String indent,
  bool isDocBlock,
  int maxWidth,
) {
  // If no line exceeds maxWidth, leave block exactly as-is.
  final anyTooLong = rawLines.any((l) => l.length > maxWidth);
  if (!anyTooLong) return rawLines;

  final openMarker = isDocBlock ? '/**' : '/*';
  final closeMarker = '*/';
  final innerPrefix = '$indent * ';
  final innerWidth = maxWidth - innerPrefix.length;

  final result = <String>[];

  // Opening line
  result.add(indent + openMarker);

  // Process all inner lines (including possible content on the first and last).
  for (var idx = 0; idx < rawLines.length; idx++) {
    final raw = rawLines[idx];
    final trimmedLeft = raw.trimLeft();
    var lineText = trimmedLeft;

    // Strip the top-level open / close markers from content as we go,
    // since we're normalizing to a multi-line block with "*" inner lines.
    final isFirst = idx == 0;
    final isLast = idx == rawLines.length - 1;

    // Remove opening marker from first line
    if (isFirst) {
      if (lineText.startsWith(openMarker)) {
        lineText = lineText.substring(openMarker.length).trimLeft();
      } else if (lineText.startsWith('/*')) {
        lineText = lineText.substring(2).trimLeft();
      }
    }

    // Remove closing marker if it's present on this line
    final endIndex = lineText.indexOf(closeMarker);
    if (endIndex != -1) {
      lineText = lineText.substring(0, endIndex).trimRight();
    }

    // Skip the pure opening and pure closing lines as content carriers.
    if (isFirst && lineText.isEmpty) {
      continue;
    }
    if (isLast && lineText.isEmpty) {
      continue;
    }

    // Inner content:
    // Common pattern: "* text" or " * text".
    lineText = lineText.trimLeft();
    if (lineText.startsWith('*')) {
      lineText = lineText.substring(1).trimLeft();
    }

    final content = lineText;

    // Blank inner line => just " *"
    if (content.trim().isEmpty) {
      result.add('$indent *');
      continue;
    }

    if (innerWidth <= 0) {
      // Degenerate; just dump the content in one line.
      result.add(innerPrefix + content.trim());
      continue;
    }

    // Wrap this single line's content independently.
    result.addAll(_wrapText(content.trim(), innerPrefix, innerWidth));
  }

  // Closing line
  result.add('$indent $closeMarker');

  return result;
}

List<String> _wrapText(String text, String prefix, int width) {
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final lines = <String>[];

  var current = '';

  for (final w in words) {
    if (current.isEmpty) {
      current = w;
    } else if (current.length + 1 + w.length <= width) {
      current += ' $w';
    } else {
      lines.add(prefix + current);
      current = w;
    }
  }

  if (current.isNotEmpty) {
    lines.add(prefix + current);
  }

  return lines;
}

bool _listsEqual(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
