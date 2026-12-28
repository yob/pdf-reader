# pdf-reader conventions

pdf-reader is a low-level Ruby library for reading PDF files. It supports a
wide range of rubies and a long tail of odd real-world PDFs, so most changes
are small, defensive fixes backed by a fixture that shows the problem.

This file is advisory. Any check that matters is enforced by CI.

## Checks

CI runs these on every PR. Run them all before opening one:

- `bundle exec rspec` runs the specs.
- `bundle exec srb tc --enable-experimental-rbs-comments` runs Sorbet.
- `bundle exec rake quality` runs cane. Lines are at most 100 characters and
  methods have an ABC score of at most 20. Main sits at the 11 allowed
  violations, so a new violation fails CI.
- `bundle exec ./scripts/require-strict-typing` checks that every file under
  `lib/` is `typed: strict`, apart from the exceptions it lists.

## Ruby compatibility

The gem supports Ruby 2.1 or better, plus JRuby and TruffleRuby. See
`required_ruby_version` in `pdf-reader.gemspec` for the current minimum, and
`.buildkite/pipeline.yml` for the full list of versions CI tests. Code in
`lib/` must run on all of them:

- Avoid syntax and methods newer than Ruby 2.1, such as `<<~` heredocs,
  `String#match?`, `&.`, `then`, endless methods and pattern matching. Specs
  run on Ruby 2.1 too, so the same applies to them. When a newer method is
  worth it on a hot path, feature-detect it, as `Parser#match?` does.
- Avoid new runtime dependencies where possible. One might be considered when
  it brings enough benefit, but it must also work on every supported ruby.
  `Gemfile-legacy` pins old versions of the existing ones for rubies older
  than 3.3, where Sorbet can't load.
- When JRuby behaves differently (zlib streaming, for example), work around it
  for JRuby alone and keep the normal path on the other rubies.

## Source files

- New files in `lib/` start with `# coding: utf-8`, `# typed: strict` and
  `# frozen_string_literal: true`.
- Types are inline RBS comments, not `sig` blocks or a separate RBI file:
  `#: (Integer, String) -> void` above a method, `#: Integer` after a constant
  or instance variable. The RBI and RBS files in the gem are generated at
  release time.
- Give every class a comment that says what it's for. Comments explain why
  code exists, and may cite the PDF spec section ("PDF 32000-1:2008 section
  9.3.6") or the issue or PR that motivated it ("(#676)").
- Prefer not mutating hashes that are passed around internally. Keep the
  parser a parser: resolving indirect references belongs in `ObjectHash`.
- Raise `PDF::Reader::MalformedPDFError` for broken input and
  `PDF::Reader::UnsupportedFeatureError` for valid PDF features we don't
  handle. Never let a crafted file cause unbounded recursion, memory or CPU;
  guard with a limit constant such as `Filter::MAX_OUTPUT_BYTES` and raise
  `MalformedPDFError` instead.
- Be lenient with files that break the spec in ways viewers accept, like a
  missing end-of-data marker or an out of range `/Rotate`. Use the spec's
  default when an entry is missing.

## Public API

- Keep the API small. `Page#runs` exists so callers can build their own
  layout logic, and new features should be opt-in keyword options
  (`skip_invisible: true`) rather than changes to existing output.
- New user-facing features get an example in the README, and a script in
  `examples/` when they need more than a few lines.

## Specs

- Unit specs live in `spec/reader/`, mirroring `lib/pdf/reader/`.
- Most fixes need a fixture PDF in `spec/data/` that reproduces the problem.
  Small, hand-written PDFs that isolate one behaviour are preferred. Ideally
  the page shows text that describes what the fixture tests, so anyone
  opening it in a viewer knows what to look for. Files
  that should raise go in `spec/data/invalid/`, with specs in
  `spec/integration_invalid_spec.rb`.
- After adding or changing a fixture, run `bundle exec rake integrity_yaml`
  and commit the updated `spec/integrity.yml`.
- `spec/integration_spec.rb` has one top-level context per fixture, using
  `pdf_spec_file("name")`. Add new checks for an existing fixture inside its
  context; a spec fails if a fixture appears in two contexts.
- Checks that read a whole file through the public API, like metadata or
  page text, belong in the integration specs, not in `reader_spec.rb`.
- Use `expect` syntax. `should` is disabled.
- A spec for a fix should fail without the fix. Say what the old output was
  in the commit message or PR.

## Commits and pull requests

- One logical change per PR, with a subject in sentence case and the
  imperative mood that says what changes for users: "Decode LZW streams
  without an EOD code", "Fix page rotation when Rotate is less than 0".
- Commit messages and PR descriptions are short plain prose. Explain the
  cause, what changed and the before and after output, and mention which
  fixtures and specs cover it.
- Don't edit `CHANGELOG` or the gem version. The maintainer updates both when
  preparing a release.
- Security problems (denial of service from malicious files, for example) go
  through a GitHub security advisory, not a public issue or PR.
