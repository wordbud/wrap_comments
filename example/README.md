# wrap_comments example

Install the tool:

```bash
dart pub global activate wrap_comments
```

Wrap every Dart comment under the current directory to 80 columns, the
default:

```bash
wrap_comments
```

Wrap the comments under `lib/` to 60 columns:

```bash
wrap_comments lib --max-width=60
```

## Before and after

`lib/greeting.dart` before:

```dart
/// Returns a greeting for [name], in the language given by [locale] when there is one.
String greet(String name, {String? locale}) {
  // Fall back to English when no locale is given or the locale is not supported.
  return 'Hello, $name!';
}
```

After `wrap_comments lib --max-width=60`:

```dart
/// Returns a greeting for [name], in the language given by
/// [locale] when there is one.
String greet(String name, {String? locale}) {
  // Fall back to English when no locale is given or the
  // locale is not supported.
  return 'Hello, $name!';
}
```

The run prints:

```
Wrapping comments under "lib" (maxWidth=60)…
Done. Processed 1 Dart file(s); changed 1.
```

## Leaving files alone

A `wrap_comments.yaml` beside your `pubspec.yaml` keeps a run out of
directories and files you don't want changed:

```yaml
# Never enter a directory with one of these names.
exclude_dirs:
  - generated

# Leave a file untouched when its first line starts with one of these.
skip_files_starting_with:
  - '// GENERATED FILE - DO NOT EDIT'
```
