# ADR 0013: 依存の更新は、Renovate の GitHub App で、週に 1 回、人がマージする PR にする

- 状態: 決定
- 日付: 2026-12-02

## 背景
- ツール・action・イメージ・chart は、版とチェックサム・SHA・digest で固定している (ADR 0005)。固定したままだと、脆弱性の修正が入らない。
- CLAUDE.md で、依存の更新は Renovate に決めてある (Helm の chart、Terraform、ArgoCD のマニフェストまで対象にできるため)。
- 版をそろえる必要がある組がある: Go (mise と Dockerfile)、ArgoCD の chart (Terraform と kind のスクリプト)、Kyverno (chart と CLI)、kind (CLI と node のイメージ)、雛形とサービスの go.mod。

## 選択肢
1. **Mend の Renovate の GitHub App (ホスト型)**: 鍵・トークンを作らずに済む。設定はリポジトリの `.github/renovate.json5` だけ。
2. GitHub Actions で Renovate を自分で動かす: PR を作るのに PAT か GitHub App の鍵が要る (`GITHUB_TOKEN` で作った PR では CI が動かない)。**鍵ファイルを作らない**方針に合わない。
3. Dependabot: Terraform の `helm_release`、ArgoCD の Application、mise、`mise.lock` を扱えない (未確認。Renovate はドキュメントで対応を確かめた)。

## 決定
- 1 にする。設定は [.github/renovate.json5](../../.github/renovate.json5)。
- `config:best-practices` をもとにする。PR は週に 1 回 (月曜の早朝)、同時に 5 本まで。
- 【公開から 7 日たった版だけ】`minimumReleaseAge: 7 days` と `internalChecksFilter: strict`。公開の直後に差し替えられた版や、乗っ取られて出た版を避けるため。
- 【マージは人が行う (automerge しない)】chart の版を上げる PR は、マージすると ArgoCD がクラスタに入れる。
- 版をそろえる組は、`groupName` で 1 つの PR にする (背景の組)。
- 対象から外すもの:
  - 自分のイメージ (`ghcr.io/someone785/*`): dev は CI、prod は昇格の PR で書き換える (ADR 0009)。
  - kubectl のマイナー以上: クラスタの版 (±1 マイナー) に人が合わせる。
  - promtool: OTel Demo の chart に同梱の Prometheus に人が合わせる。
- 既定で対象にならないものは、設定で足す: pre-commit (opt-in)、ArgoCD (ファイルの場所)、workflow の `MISE_VERSION`・`scripts/kind-up.sh`・`kind/cluster.yaml` (正規表現の custom manager)。

## 結果
- 2026-12-02 に、2 週間以上前の Renovate (44.252.7) の `renovate-config-validator --strict` で設定が通った。`--platform=local --dry-run=extract` で、上の固定箇所がすべて読み取られることを確かめた (版の検索は GitHub のトークンが要るので、手元では行っていない)。
- 【`mise.lock` は Renovate が `mise lock` で更新する】Renovate のドキュメントでは、mise 2026.7.12 以上なら safe mode で実行し、そうでなければ lock を更新しない。Mend の App の環境の mise の版は**未確認**。lock が更新されなければ、CI の `mise install --locked` が落ちるので、気付ける。
- 【ADR 0005 の「チェックサムを公式の値と照らす」は、PR の差分で行う】`mise lock` が書いたチェックサムと `provenance` を、PR で確かめてからマージする。
- 【go.mod の `go` の行は上げない】Renovate の既定。Go 本体の版は mise と Dockerfile のイメージ (グループ `Go`) で上げる。
- Mend の App の料金・権限は**未確認**。インストールの画面で確かめる。
- 2026-12-02 にアプリを入れて確かめたこと:
  - Dependency Dashboard (issue #4) に、固定箇所がすべて出た。グループ (ArgoCD の chart、Kyverno、Go) と対象外 (kubectl のマイナー以上、promtool、自分のイメージ) も設定どおりだった。
  - 試しに gitleaks 8.30.1 の PR (#5) を作らせた。【Mend の App は `mise.lock` も更新した】(上の未確認が片付いた)。チェックサムは gitleaks の公式の `checksums.txt` と 5 つとも一致した。CI (checks、plan) と `renovate/stability-days` が通った。
  - Mend の App は「Renovate Only」(有料の契約は不要)、モードは「Scan and Alert」(「Scan Only」は silent で PR を作らない) にした。
