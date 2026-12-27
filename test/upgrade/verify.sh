#!/bin/sh
# Redmine 2.4 時代の redmine_backlogs のスキーマ (plugin migration 049 まで) からの移行を検証する。
# Redmine のルートで実行する。test 環境の DB を作り直すので、捨ててよい DB を指定すること。
set -e
export RAILS_ENV=test
# Rails は空の DB に db/schema.rb を読み込むため、存在しないパスを指定して migration を実行させる
export SCHEMA="${TMPDIR:-/tmp}/rb_upgrade_schema_$$.rb"
trap 'rm -f "$SCHEMA"' EXIT
P=plugins/redmine_backlogs
bin/rails db:drop >/dev/null
bin/rails db:create >/dev/null
bin/rails db:migrate >/dev/null
bin/rails redmine:plugins:migrate NAME=redmine_backlogs VERSION=49 >/dev/null
bin/rails runner $P/test/upgrade/seed.rb
bin/rails redmine:plugins:migrate NAME=redmine_backlogs >/dev/null
bin/rails runner $P/test/upgrade/check.rb
