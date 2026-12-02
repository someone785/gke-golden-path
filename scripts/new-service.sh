#!/usr/bin/env bash
# ゴールデンパスのテンプレート (templates/service-go/) から、新しいサービスを作る (ADR 0011)。
# 「このプロジェクトで示したいこと」の 1。
#
# 使い方: scripts/new-service.sh <サービス名>     例: scripts/new-service.sh stargazer
#
# 作るもの:
#   services/<名前>/                        Go のコード、テスト、Dockerfile、README
#   gitops/workloads/<名前>/base/           Deployment、Service
#   gitops/workloads/<名前>/overlays/dev/   dev (digest は最初の main のビルドの後に CI が足す)
# 【prod の overlay は作らない】最初の昇格 (scripts/promote.sh) で作る。それまで prod には出さない。
#
# あとは、作ったファイルをコミットして PR を出す。CI・dev へのデプロイ・Kyverno の検査は、置くだけで対象になる。
# 冪等: 同じ名前のサービスがすでにあれば、何も変えずに止まる。
set -euo pipefail

cd "$(dirname "$0")/.."

name="${1:?サービス名を指定する (例: scripts/new-service.sh stargazer)}"
template="templates/service-go"
placeholder="__SERVICE__"

# 名前は、namespace (<名前>-dev / <名前>-prod)、イメージ名、Go のモジュールのパスに使う。
# 【namespace は 63 文字まで】-prod を足しても収まり、読みやすい長さにする
if [[ ! "${name}" =~ ^[a-z][a-z0-9-]{1,23}[a-z0-9]$ ]]; then
  echo "サービス名は、小文字の英字で始まり、小文字の英数字と - だけの 3〜25 文字にする: ${name}" >&2
  exit 1
fi
if [[ "${name}" == "otel-demo" ]]; then
  echo "${name} は OTel Demo が使っているので使えない" >&2
  exit 1
fi
for dir in "services/${name}" "gitops/workloads/${name}"; do
  if [[ -e "${dir}" ]]; then
    echo "${dir} はすでにある。何も変えない" >&2
    exit 1
  fi
done

mkdir -p "services/${name}" "gitops/workloads/${name}/overlays"
cp -r "${template}/service/." "services/${name}/"
cp -r "${template}/gitops/base" "gitops/workloads/${name}/base"
cp -r "${template}/gitops/overlays/dev" "gitops/workloads/${name}/overlays/dev"

# 目印をサービス名に置き換える (ファイルの中身だけ。ファイル名には目印を使っていない)
grep -rlZ "${placeholder}" "services/${name}" "gitops/workloads/${name}" \
  | xargs -0 -r sed -i "s/${placeholder}/${name}/g"

if grep -rq "${placeholder}" "services/${name}" "gitops/workloads/${name}"; then
  echo "【置き換え忘れがある】${placeholder} が残っている" >&2
  exit 1
fi

cat <<EOF
== ${name} を作った
  services/${name}/
  gitops/workloads/${name}/ (base、overlays/dev)

次にやること:
  1. 手元で確かめる:  (cd services/${name} && go test -race ./...)
  2. ブランチを切ってコミットし、PR を出す (CI がテスト・検査・SBOM・署名を行う)
  3. マージすると、CI が dev の digest を書き込み、ArgoCD が ${name}-dev に入れる
  4. dev で確かめたら:  scripts/promote.sh ${name}
EOF
