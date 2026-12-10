# wrap_comments

A command-line tool to wrap Dart comments to a specified maximum width.

On pub.dev: [pub.dev/packages/wrap_comments](https://pub.dev/packages/wrap_comments)

## Installation

```bash
dart pub global activate wrap_comments
```

## Usage

```bash
wrap_comments [directory] [--max-width=<number>]
```

### Arguments

- `directory` (optional): The root directory to process. Defaults to the current directory (`.`).
- `--max-width=<number>` (optional): Maximum line width for comments. Defaults to `80`.

### Examples

Wrap comments in the current directory (including all subdirectories) with the default width (80):

```bash
wrap_comments
```

Wrap comments in a specific directory:

```bash
wrap_comments lib/
```

Wrap comments with a custom max width:

```bash
wrap_comments --max-width=100
```

Wrap comments in a specific directory with custom width:

```bash
wrap_comments lib/ --max-width=100
```

## Behavior

- Processes all `.dart` files recursively under the specified directory
- Wraps full-line comments: line comments (`//`, `///`) and block comments (`/*`, `/**`); a comment after code on the same line is left as is
- Preserves indentation and comment markers
- Never enters `.git`, `.dart_tool` or `build` below the root
- Never enters a directory listed in `wrap_comments.yaml` anywhere below the directory holding that file, so a run whose root is, or sits inside, such a directory changes nothing
- Leaves files untouched whose first line starts with a prefix listed in `wrap_comments.yaml`
- Only modifies files that have comments exceeding the max width
- Leaves line comments within the width unchanged; a block comment with any over-long line is reflowed whole

## Configuration

An optional `wrap_comments.yaml`, in the directory being processed or, failing
that, the nearest ancestor directory that has one, adds to what a run leaves
alone:

```yaml
# Directory names never entered, besides .git, .dart_tool and build. Each
# applies to every directory below the one holding this file, so a run whose
# root is, or sits inside, such a directory changes nothing.
exclude_dirs:
  - .cache

# A file whose first line starts with any of these is left untouched, such as
# a code generator's header.
skip_files_starting_with:
  - '// GENERATED FILE - DO NOT EDIT'
```

## Output

The tool prints:
- The directory being processed and max width setting
- The number of Dart files processed and the number that were changed, or,
  when `wrap_comments.yaml` excludes the root, which `wrap_comments.yaml` that is

Example output:

```
Wrapping comments under "." (maxWidth=80)…
Done. Processed 15 Dart file(s); changed 3.
```
