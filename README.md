# wrap_comments

A command-line tool to wrap Dart comments to a specified maximum width.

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
- Wraps both line comments (`//`, `///`) and block comments (`/*`, `/**`)
- Preserves indentation and comment markers
- Skips directories: `.git`, `.dart_tool`, `build`
- Only modifies files that have comments exceeding the max width
- Leaves lines that are already within the width limit unchanged

## Output

The tool prints:
- The directory being processed and max width setting
- The number of Dart files processed
- The number of files that were changed

Example output:

```
Wrapping comments under "." (maxWidth=80)…
Done. Processed 15 Dart file(s); changed 3.
```
