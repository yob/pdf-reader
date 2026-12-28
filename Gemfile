source "https://gem.coop"

gemspec

# We require sorbet here rather than in the gemspec so we can avoid loading it in CI
# for rubies < 2.7
gem "sorbet", "0.6.13819"
# tapioca depends on rubydex, which has no precompiled binaries for ruby 4.1 yet and needs
# rust to build from source. We only need tapioca for the release, so skip it on 4.1+
gem "tapioca", "0.19.2", require: false, install_if: -> { RUBY_VERSION < "4.1" }

# For exporting RBS type annotations to a sorbet compatible RBI file
gem "spoom"

# For exporting inline RBS type annotations to an external RBS file
gem "rbs-inline", require: false

# Required by yard. Part of stdlib in older rubies, but on modern rubies it's a gem
gem "webrick"
