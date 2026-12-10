## 0.1.6

- Names its GitHub repository in `pubspec.yaml`, so pub.dev links to the source.

## 0.1.5

- Applies each `exclude_dirs` entry to every directory below the one holding `wrap_comments.yaml`, so a run whose root is, or sits inside, an excluded directory changes nothing and prints `Skipped: <wrap_comments.yaml> excludes "<root>"`.
- Resolves the root through symlinks, `.` and `..` before looking for `wrap_comments.yaml` and checking exclusions, so the configuration that applies is the one above where the root really is.

## 0.1.4

- Reads an optional `wrap_comments.yaml`, from the processed directory or its nearest ancestor, listing extra directories never to enter (`exclude_dirs`) and first-line prefixes that mark files to leave untouched (`skip_files_starting_with`), such as a code generator's header.
- Skips `.git`, `.dart_tool` and `build` only below the processed directory, so a directory that itself sits inside one of them is still processed.

## 0.1.3

- Proper code organization for command-line app, with implementation details in `lib/src/wrap_comments_impl.dart` and main function in `bin/wrap_comments.dart`.
- Adds basic readme/changelog/license.
