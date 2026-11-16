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

    group('excluding a directory the root is, or sits inside,', () {
      const config = 'exclude_dirs:\n  - third_party\n  - .cache\n';
      final content = '$_longComment\n';

      test('changes nothing when the root is that directory', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        entrypoint([p.join(tmp.path, 'third_party')]);
        expect(vendored.readAsStringSync(), content);
      });

      test('changes nothing when the root sits inside it', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        entrypoint([p.join(tmp.path, 'third_party', 'pkg', 'lib')]);
        expect(vendored.readAsStringSync(), content);
      });

      test('changes nothing when that directory is below the top level', () {
        write(configFileName, config);
        final cached = write('apps/server/.cache/db/a.dart', content);
        entrypoint([p.join(tmp.path, 'apps', 'server', '.cache')]);
        entrypoint([p.join(tmp.path, 'apps', 'server', '.cache', 'db')]);
        expect(cached.readAsStringSync(), content);
      });

      test('reads . and .. in the root as the directories they name', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        final ordinary = write('lib/a.dart', content);
        entrypoint([p.join(tmp.path, 'lib', '..', 'third_party')]);
        entrypoint([p.join(tmp.path, 'third_party', '.', 'pkg')]);
        expect(vendored.readAsStringSync(), content);
        entrypoint([p.join(tmp.path, 'third_party', '..')]);
        expect(vendored.readAsStringSync(), content);
        expect(wrapped(ordinary), isTrue);
      });

      test('applies to a root given relative to the working directory', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        final ordinary = write('lib/a.dart', content);
        final previous = Directory.current;
        addTearDown(() => Directory.current = previous);
        Directory.current = tmp;
        entrypoint(['third_party']);
        expect(vendored.readAsStringSync(), content);
        entrypoint(['.']);
        expect(vendored.readAsStringSync(), content);
        expect(wrapped(ordinary), isTrue);
      });

      test('changes nothing when the root is a symlink to it', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        Link(
          p.join(tmp.path, 'vendor'),
        ).createSync(p.join(tmp.path, 'third_party'));
        entrypoint([p.join(tmp.path, 'vendor')]);
        expect(vendored.readAsStringSync(), content);
      });

      test('reads .. after a symlink as the system does', () {
        write(configFileName, config);
        final vendored = write('third_party/pkg/lib/a.dart', content);
        Link(
          p.join(tmp.path, 'pl'),
        ).createSync(p.join(tmp.path, 'third_party', 'pkg'));
        entrypoint([p.join(tmp.path, 'pl', '..')]);
        expect(vendored.readAsStringSync(), content);
      });

      test('counts only the directories below the one holding it', () {
        write('third_party/pkg/$configFileName', config);
        final file = write('third_party/pkg/lib/a.dart', content);
        entrypoint([p.join(tmp.path, 'third_party', 'pkg')]);
        expect(wrapped(file), isTrue);
      });

      test('still walks a root inside a default skipped directory', () {
        write(configFileName, config);
        final file = write('build/pkg/lib/a.dart', content);
        entrypoint([p.join(tmp.path, 'build', 'pkg')]);
        expect(wrapped(file), isTrue);
      });
    });

    test('is read from above where a root reached by a symlink really is', () {
      write('a/$configFileName', 'exclude_dirs:\n  - .cache\n');
      write('b/$configFileName', 'exclude_dirs:\n  - c\n');
      final content = '$_longComment\n';
      final file = write('b/c/x/a.dart', content);
      Link(
        p.join(tmp.path, 'a', 'link'),
      ).createSync(p.join(tmp.path, 'b', 'c', 'x'));
      entrypoint([p.join(tmp.path, 'a', 'link', '..')]);
      expect(file.readAsStringSync(), content);
    });

    test('rejects a value that is not a list of strings', () {
      write(configFileName, 'exclude_dirs: .cache\n');
      expect(() => WrapConfig.load(tmp), throwsA(isA<FormatException>()));
    });
  });

  group('$configFileName is looked for up to', () {
    test('a Windows drive root and no further', () {
      expect(WrapConfig.configCandidates('D:\\proj\\lib', context: p.windows), [
        'D:\\proj\\lib\\$configFileName',
        'D:\\proj\\$configFileName',
        'D:\\$configFileName',
      ]);
    });

    test('a UNC share root and no further', () {
      expect(
        WrapConfig.configCandidates('\\\\srv\\share\\proj', context: p.windows),
        [
          '\\\\srv\\share\\proj\\$configFileName',
          '\\\\srv\\share\\$configFileName',
        ],
      );
    });

    test('the POSIX root', () {
      expect(WrapConfig.configCandidates('/home/proj', context: p.posix), [
        '/home/proj/$configFileName',
        '/home/$configFileName',
        '/$configFileName',
      ]);
    });
  });

  test('walks a root that sits inside a skipped directory name', () {
    final file = write('build/pkg/lib/a.dart', '$_longComment\n');
    entrypoint([p.join(tmp.path, 'build', 'pkg')]);
    expect(wrapped(file), isTrue);
  });
}
