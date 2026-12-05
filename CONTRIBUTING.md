# Contributing

## Setup

You need Ruby 3.3 or later. Bundler uses the version in `Gemfile.lock` by itself.

```sh
bundle install
bundle exec rake               # format and lint check, type check, and tests
bundle exec standardrb --fix   # format, and fix what can be fixed
bundle exec rake build         # build pkg/ottertrail-<version>.gem
```

The code follows [Standard](https://github.com/standardrb/standard). The types of the public method are in `sig/`, as RBS, and [Steep](https://github.com/soutaro/steep) checks `lib/` against them.

## Commits

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/), for example `feat: add Ottertrail.track` or `fix: trim tabs in user IDs`.

## Releasing

Versions follow [semantic versioning](https://semver.org/). The GitHub releases are the changelog: there is no `CHANGELOG.md`.

1. Change `VERSION` in `lib/ottertrail/version.rb`, and run `bundle install`, which writes the new version into `Gemfile.lock`. Commit both alone as `chore: release 0.1.0`.
2. Push the commit to `main`.
3. Wait until CI passes on that commit.
4. Push the tag: `git tag v0.1.0 && git push origin v0.1.0`.

The release workflow checks that the tag matches the version, then tests and builds the gem. It publishes the gem to RubyGems with trusted publishing, and creates a GitHub release with generated notes. A version with a letter, such as `0.2.0.beta.1`, is a prerelease: RubyGems installs it only when asked for with `--pre`, and its GitHub release is marked as a prerelease.

A version that RubyGems has already, such as one published by hand, is not published again: the workflow only creates its GitHub release. So a run that failed after publishing can run again.
