# ADR 0011: ゴールデンパスのテンプレートは、リポジトリの中の雛形とスクリプトで作る

- 状態: 決定
- 日付: 2026-12-02

## 背景
- 「このプロジェクトで示したいこと」の 1: 開発者がテンプレート (ゴールデンパス) から新しいサービスを作る。
- 作ったサービスは、何も足さずに 2〜4 (CI の検査・SBOM・署名、dev / prod、Kyverno) に乗ることを見せたい。
- Backstage のソフトウェアテンプレートはフェーズ 4 (余裕があれば) にしている (CLAUDE.md)。

## 選択肢
1. **`templates/service-go/` の雛形と、`scripts/new-service.sh` でコピーして名前を置き換える**: 部品を足さない。雛形がリポジトリにあるので、変更が PR で見える。
2. cookiecutter / copier: Python のツールが要る。置き換えの機能は豊富だが、今の雛形には目印 1 つで足りる。
3. Backstage: フェーズ 4。サーバーとデータベースが要る。
4. GitHub の template repository: サービスごとにリポジトリが分かれる。このプロジェクトは 1 つのリポジトリで GitOps を回しているので合わない。

## 決定
- 1 にする。雛形は greeter (`services/greeter`) から作り、サービス名のところを目印 `__SERVICE__` にした。
  - `templates/service-go/service/`: Go のコード、テスト、Dockerfile、README
  - `templates/service-go/gitops/`: Kustomize の base、`overlays/dev`、`overlays/prod`
- `scripts/new-service.sh <名前>` は `services/<名前>/` と `gitops/workloads/<名前>/` (base と overlays/dev) を作る。
- 【prod の overlay は、最初の昇格で作る】新しいサービスには、prod に出せる (dev で確かめた) イメージがまだない。最初から置くと、digest のない prod の Application が Degraded のままになる。`scripts/promote.sh` が、prod の overlay がなければ雛形から作る。
- 【dev の overlay にも、最初は digest を書かない】最初の main のビルドの後に、CI (images.yml の deploy-dev) が `kustomize edit set image` で足す。
- CI (ci.yml) で、毎回、雛形から `ci-smoke` を作り、テスト・`kustomize build`・イメージのビルド・trivy が通るかを確かめる。

## 結果
- 新しいサービスは、`services/` と `gitops/workloads/` にファイルを置くだけで、images.yml (Dockerfile のあるディレクトリを探す)、ApplicationSet (`overlays/*` を探す)、Kyverno の対象になる。
- 【マージの直後の数分は、dev の Pod が作られない】digest がないので Kyverno (ADR 0010) が拒否する。deploy-dev が digest を書き込み、ArgoCD が同期すると動く。
- 【雛形と greeter は別々に変わる】greeter を直しても雛形には反映されない。雛形に入れたい直しは、`templates/service-go/` にも入れる。
- 【Go の依存 (go.sum) も雛形に入っている】Renovate (フェーズ 3 のステップ 8) で、雛形の go.mod も更新の対象にする。
- 2026-12-02 に手元 (リポジトリのコピー) で確かめたこと: `stargazer` を作り、テスト・`kustomize build`・イメージのビルド・trivy (0 件) が通った。同じ名前での 2 回目の実行と、不正な名前は止まった。digest のない dev の overlay に `kustomize edit set image` で digest を足せた。
- 2026-12-02 に kind で通しで確かめたこと: `scripts/new-service.sh stargazer` → PR #2 (CI が通り、PR の署名のイメージは Kyverno が拒否) → マージ → deploy-dev → `stargazer-dev` が Running → `scripts/promote.sh stargazer` が prod の overlay を雛形から作って PR #3 → マージ → `stargazer-prod` (2 台) が Running。新しいサービスのために、CI・ApplicationSet・Kyverno のどれにも手を入れなかった。
- 【マージの直後、Application ができるまで数分かかる】ApplicationSet が Git を読み直すまで待つ。
- 【images.yml は全サービスをビルドする】サービスを足すと、ほかのサービスの dev の digest も変わる。prod は昇格の PR でしか変わらないので、prod への影響はない。
