# フェーズ 3 のデモの段取り表

フェーズ 3 の完了の条件「このプロジェクトで示したいこと (CLAUDE.md) の 1〜5 が通しで動く」を、GKE で通して動かし、スクリーンショットと時系列で記録するための段取り (フェーズ 3 のステップ 10)。
部品ごとの確認は済んでいる (kind で 1〜4: `docs/progress.md` の 2026-12-02、GKE で 5: 同じ日のステップ 7・9)。今回は**新しいサービスを 1 つ作り、prod に出るまでを GKE の上で一続きに見せる**。

**見せたい流れ**: テンプレートから `comet` を作る (1) → PR で CI がテスト・脆弱性検査・SBOM・署名を行う (2) → PR の署名のイメージは Kyverno が拒否する (4) → マージすると dev に入る (3) → 昇格の PR で prod に入る (3) → SLO のルールとダッシュボードが付いている (5)

- かかる時間: クラスタの作成から destroy まで約 1.5 時間 (約 30〜40 円)
- 成果物: `docs/demo/phase3.md` (時系列とスクリーンショット)。`comet` はリポジトリに残す (3 つ目のサービスとして)
- 流れの 6 (障害 → アラート → トレースで原因の特定) はフェーズ 2 で記録済みなので、今回は扱わない。Slack への通知は、ステップ 9 の記録 (`docs/demo/images/phase3/01・02`) を使う

## 準備

### 1. 手元を最新にする
```bash
git switch main && git pull --ff-only && git status --short   # 何も出ないこと
```

### 2. クラスタを作る (課金が始まる)
README の手順 3・4 のとおり (本体 `14 to add` → `get-credentials` → platform `2 to add`)。plan の結果は、いつもどおり apply の前に Claude に見せる。

### 3. 待つ (すべて Synced / Healthy になるまで。約 10 分)
```bash
kubectl get applications -n argocd
```
- 【作った直後に checkout の page のアラートが一度鳴る】起動中の失敗 (checkout の Runbook)。デモとは関係ないので、気にしない。
- 待っている間に、下の「本番」の場面 1〜3 (GitHub だけで進む部分) を始めてよい。

### 4. port-forward (4 つの端末)
```bash
kubectl -n otel-demo port-forward svc/frontend-proxy 8080:8080
kubectl -n otel-demo port-forward svc/prometheus 9090:9090
kubectl -n argocd port-forward svc/argocd-server 8081:80
kubectl -n otel-demo port-forward svc/alertmanager 9093:9093
```

### 5. ブラウザのタブ
| # | タブ | URL |
|---|---|---|
| 1 | GitHub の PR (作った後に開く) | `https://github.com/someone785/gke-golden-path/pulls` |
| 2 | ArgoCD (Applications の一覧) | http://localhost:8081/ (【https ではなく http】) |
| 3 | Grafana の `Demo Dashboard` | http://localhost:8080/grafana/ |
| 4 | Prometheus のアラートのルール | http://localhost:9090/alerts |

ArgoCD のユーザーは `admin`。パスワードは README の手順 5 (【画面に写さない】)。

### 6. 時刻の記録
【手での記録はしなくてよい】Claude が後から取り戻す:
- PR・CI・マージ・deploy-dev のコミット: GitHub の API (`gh`)
- dev / prod に入った時刻: Kubernetes の Pod の作成時刻 (場面ごとの `kubectl` の出力)
- SLO のルール: Prometheus の API

### 7. スクリーンショットの注意
- 【写さない】ArgoCD のパスワード、プロジェクト ID (gcloud の出力、Jaeger の span の Resource)、Slack の Webhook の URL、ブラウザの他のタブ、通知
- 置き場所は `docs/demo/images/phase3/` (01〜03 はステップ 9 の分)。撮ったものを貼ってもらえれば、Claude が名前を付けて置く

## 本番

| 場面 | 流れ | 操作 | 撮るもの (ファイル名) |
|---|---|---|---|
| 1. 作る | 1 | 下のコマンド A (ブランチを切り、テンプレートから `comet` を作り、テストする) | (端末の出力を `out.txt` に保存する。撮らなくてよい) |
| 2. PR | 1・2 | 下のコマンド B (コミットして PR を作る) | — |
| 3. CI | 2 | タブ 1 で PR を開き、checks が通るまで待つ (約 3 分) | PR の checks がすべて緑 (`10-pr-checks.png`) |
| 4. PR のイメージを拒否 | 4 | Claude が PR のイメージの digest を渡すので、コマンド C を実行する | (端末の出力を保存する) |
| 5. マージ → dev | 3 | `gh pr merge` (下のコマンド D)。約 5 分で deploy-dev のコミットができ、ArgoCD が `comet-dev` を作る | ArgoCD の一覧に `comet-dev` が Synced / Healthy (`11-argocd-comet-dev.png`) |
| 6. 昇格 → prod | 3 | `scripts/promote.sh comet` → PR をマージ (下のコマンド E) | ArgoCD の一覧に `comet-prod` (`12-argocd-comet-prod.png`)、昇格の PR (`13-promote-pr.png`) |
| 7. 方針違反を拒否 | 4 | コマンド F (タグで参照した、ほかのレジストリのイメージ) | (端末の出力を保存する) |
| 8. SLO のルール | 5 | タブ 4 で `Comet` を検索する | `CometRequestsErrorBudgetBurn` のルールが入っている (`14-prometheus-comet-rule.png`) |
| 9. ダッシュボード | 5 | Claude が comet-prod にリクエストを送るので、コマンド G の port-forward をつなぐ。2〜3 分後に、タブ 3 で service に `comet` を選ぶ | `comet` の `GET /hello` が出ている (`15-grafana-comet.png`) |

### コマンド A (場面 1)
```bash
git switch -c feat/comet && scripts/new-service.sh comet 2>&1 | tee out.txt && (cd services/comet && go test -race ./...) 2>&1 | tee -a out.txt
```

### コマンド B (場面 2)
`new-service.sh` が作ったものをまとめてコミットする (【git add はパスを指定する】):
```bash
git add services/comet gitops/workloads/comet docs/runbooks/comet.md gitops/workloads/otel-demo/values-slo-rules.yaml
git status --short   # 上の 4 つ以外に変更がないこと
git commit -m "feat(services): add comet from the golden path template

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git push -u origin feat/comet
gh pr create --fill --base main
```

### コマンド C (場面 4。`<digest>` は Claude が渡す)
```bash
kubectl apply --dry-run=server -f - <<'EOF' 2>&1 | tee -a out.txt
apiVersion: v1
kind: Pod
metadata:
  name: pr-image
  namespace: greeter-dev
spec:
  securityContext:
    runAsNonRoot: true
  containers:
    - name: comet
      image: ghcr.io/someone785/comet@<digest>
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: ["ALL"]
      resources:
        limits:
          memory: 64Mi
EOF
```
「main の CI (images.yml) の署名がない」で拒否されれば成功。

### コマンド D (場面 5)
```bash
gh pr merge --merge --delete-branch && git switch main && git pull --ff-only
```
5 分ほど待ってから:
```bash
git pull --ff-only && kubectl -n comet-dev get pods -o wide 2>&1 | tee -a out.txt
```

### コマンド E (場面 6)
```bash
scripts/promote.sh comet 2>&1 | tee -a out.txt
```
PR の checks が通ったら (Claude が見る):
```bash
gh pr merge promote/comet-<digest の先頭 12 文字> --merge --delete-branch && git pull --ff-only
```
数分後に:
```bash
kubectl -n comet-prod get pods -o wide 2>&1 | tee -a out.txt
```

### コマンド F (場面 7)
```bash
kubectl -n comet-dev run nginx --image=docker.io/library/nginx:1.29 --dry-run=server 2>&1 | tee -a out.txt
```
`workload-baseline` が、レジストリ・digest・メモリの上限・root の禁止の違反で拒否すれば成功。

### コマンド G (場面 9)
```bash
kubectl -n comet-prod port-forward svc/comet 8082:80
```

### うまくいかなかったとき
- 場面 5 で `comet-dev` の Application ができない: ApplicationSet が Git を読み直すまで数分かかる (kind でも同じ)。急ぐなら `kubectl -n argocd annotate applicationset workloads argocd.argoproj.io/application-set-refresh=true --overwrite`。
- 場面 5 で Pod が作られない (Kyverno の拒否): deploy-dev が digest を書き込む前は、digest がないので拒否されるのが正しい。deploy-dev のコミットを待つ。
- 場面 8 でルールが出ない: otel-demo の Application が同期し、Prometheus が設定を読み直すまで数分かかる。`kubectl get application otel-demo -n argocd` が Synced になってから再読み込みする。

## 後片付け
1. README の手順 6 で destroy する。残っているリソースがないことを確かめる (`gcloud container clusters list` などが 0 件)。
2. `out.txt` とスクリーンショットを Claude に渡し、`docs/demo/phase3.md` を書く。README と `docs/progress.md` を更新して、フェーズ 3 を完了にする。
