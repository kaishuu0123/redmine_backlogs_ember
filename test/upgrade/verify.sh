#!/bin/sh
# 旧 redmine_backlogs (Redmine 2.4 時代、plugin migration 049 まで) の DB からの移行を検証する。
# Redmine の root ディレクトリで実行する。test 環境の DB を作り直すので、捨ててよい DB を指定すること。
set -e
export RAILS_ENV=test
# Rails は空の DB に db/schema.rb を読み込むため、存在しないパスを指定して migration を実行させる
export SCHEMA="${TMPDIR:-/tmp}/rb_upgrade_schema_$$.rb"
LOG="${TMPDIR:-/tmp}/rb_upgrade_log_$$.txt"
trap 'rm -f "$SCHEMA" "$LOG"' EXIT
P=plugins/redmine_backlogs_ember
bin/rails db:drop >/dev/null
bin/rails db:create >/dev/null
bin/rails db:migrate >/dev/null
bin/rails redmine:plugins:migrate NAME=redmine_backlogs_ember VERSION=49 >/dev/null
bin/rails runner $P/test/upgrade/seed.rb

# 引き継ぐ前の migration は、何も変更せずに止まる
if bin/rails redmine:plugins:migrate NAME=redmine_backlogs_ember >"$LOG" 2>&1; then
  echo "NG migration ran without take_over"; exit 1
fi
grep -q 'redmine:backlogs:take_over' "$LOG" || { echo "NG no guidance"; cat "$LOG"; exit 1; }
echo "ok stopped before take_over"

bin/rails redmine:backlogs:take_over
bin/rails redmine:backlogs:take_over | grep -q 'Nothing to take over' && echo "ok take_over is repeatable"
bin/rails redmine:plugins:migrate NAME=redmine_backlogs_ember >/dev/null
bin/rails runner $P/test/upgrade/check.rb
