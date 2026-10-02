import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:wrap_comments/src/wrap_comments_entrypoint.dart';

final _longComment = '// ${List.filled(30, 'word').join(' ')}';
const _header = '// GENERATED FILE - DO NOT EDIT';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('wrap_comments_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File write(String relative, String content) =>
      File(p.join(tmp.path, relative))
        ..createSync(recursive: true)
        ..writeAsStringSync(content);

  bool wrapped(File file) =>
      file.readAsLinesSync().every((line) => line.length <= defaultMaxWidth);

  test('wraps a long comment in an ordinary file', () {
    final file = write('lib/a.dart', '$_longComment\nvoid f() {}\n');
    entrypoint([tmp.path]);
    expect(wrapped(file), isTrue);
  });

  group('without a $configFileName', () {
    test('never enters the default skipped directories', () {
      final content = '$_longComment\n';
      final files = [
        for (final dir in defaultSkipDirs) write('$dir/x.dart', content),
      ];
      entrypoint([tmp.path]);
      for (final file in files) {
        expect(file.readAsStringSync(), content, reason: file.path);
      }
    });

    test('wraps every other file, whatever its first line', () {
      final file = write('lib/a.dart', '$_header\n$_longComment\n');
      entrypoint([tmp.path]);
      expect(wrapped(file), isTrue);
    });
  });

  group('with a $configFileName', () {
    test('never enters the directories it excludes', () {
      write(configFileName, 'exclude_dirs:\n  - .cache\n');
      final content = '$_longComment\n';
      final excluded = write('.cache/x.dart', content);
      final ordinary = write('lib/a.dart', content);
      entrypoint([tmp.path]);
      expect(excluded.readAsStringSync(), content);
      expect(wrapped(ordinary), isTrue);
    });

    test('leaves files starting with a listed prefix untouched', () {
      write(configFileName, "skip_files_starting_with:\n  - '$_header'\n");
      final content = '$_header\n$_longComment\n';
      final skipped = write('lib/generated.dart', content);
      entrypoint([tmp.path]);
      expect(skipped.readAsStringSync(), content);
    });

    test('applies when it sits in an ancestor of the root', () {
      write(configFileName, 'exclude_dirs:\n  - .cache\n');
      final content = '$_longComment\n';
      final excluded = write('pkg/.cache/x.dart', content);
      entrypoint([p.join(tmp.path, 'pkg')]);
      expect(excluded.readAsStringSync(), content);
    });

    test('rejects a value that is not a list of strings', () {
      write(configFileName, 'exclude_dirs: .cache\n');
      expect(() => WrapConfig.load(tmp), throwsA(isA<FormatException>()));
    });
  });

  test('walks a root that sits inside a skipped directory name', () {
    final file = write('build/pkg/lib/a.dart', '$_longComment\n');
    entrypoint([p.join(tmp.path, 'build', 'pkg')]);
    expect(wrapped(file), isTrue);
  });
}
