# ADR 0014: 秘密は Secret Manager に置き、External Secrets Operator が Workload Identity (GSA なし) で読む

- 状態: 決定
- 日付: 2026-12-02

## 背景
- CLAUDE.md: 秘密は External Secrets Operator + Secret Manager。Secret をマニフェストに直接書かない。Pod から GCP へは Workload Identity。鍵ファイルは作らない。
- 最初の使い道は、Alertmanager の通知先 (Slack の Incoming Webhook の URL)。流れの 5・6 の「アラートが鳴る」を、人が気付ける場所に届ける。URL を知っていれば誰でも投稿できるので、秘密として扱う。
- 本体の Terraform (クラスタ) は作っては消す。kind には Workload Identity がない。

## 選択肢
認証:
1. **Kubernetes の ServiceAccount に直接権限を付ける (Workload Identity Federation for GKE の直接のアクセス)**: GSA を作らない。IAM の principal は `principal://iam.googleapis.com/projects/<番号>/locations/global/workloadIdentityPools/<プロジェクト ID>.svc.id.goog/subject/ns/<ns>/sa/<KSA>` (GKE のドキュメント)。Secret Manager は、この方式に制限がないサービスとして載っている (IAM の対応サービスの表)。
2. GSA を作り、KSA と紐付ける: 部品 (GSA、紐付けの IAM、annotation) が増える。1 で足りる。
3. GSA の鍵を Secret に入れる: 鍵ファイルを作らない方針に反する。

秘密の入れ物の置き場所:
1. **bootstrap**: クラスタを消しても値が残る。作り直しのたびに値を入れ直さずに済む。
2. 本体: destroy のたびに値が消える。

## 決定
- 認証は 1。`ClusterSecretStore` に `auth` も `projectID` も書かない。ESO (v2.15.0) は、`auth` がなければ Application Default Credentials (GKE のメタデータサーバー) を使い、`projectID` がなければメタデータサーバーから取る (ESO のソースの `providers/v1/gcp/secretmanager/auth.go`、`provider.go`)。**プロジェクト ID を Git に書かずに済む。**
- 秘密の入れ物は bootstrap (`terraform/bootstrap/secrets.tf`)。**値は Terraform で扱わない** (state に平文で残るため)。ユーザーが `gcloud secrets versions add` で標準入力から入れる (README)。
- 読む権限 (`roles/secretmanager.secretAccessor`) は、秘密ごとに、本体 (`terraform/secrets.tf`) でクラスタの後に付ける。クラスタと一緒に消える。
- ESO は GKE だけに入れる (`gitops/apps/gke/external-secrets.yaml`、chart 2.15.0)。設定 (`ClusterSecretStore`、`ExternalSecret`) は `gitops/platform/external-secrets/`。
- Alertmanager は、Secret を `extraSecretMounts` でファイルとしてマウントし、`slack_configs.api_url_file` で読む。URL は ConfigMap にも入らない。

## 結果
- 本体の plan は `13 to add` から `14 to add` になる。bootstrap には API と秘密の 2 つが増える。
- 【Secret ができる前に Alertmanager が起動しても止まらない】マウントを `optional: true` にした。Alertmanager v0.34.1 は、`api_url_file` のファイルがなくても起動する (手元の Docker で確かめた。ファイルは通知を送るときに読む)。
- 【Webhook の URL を変えたら、最長 1 時間で反映される】ExternalSecret の `refreshInterval: 1h`。
- 手元で確かめたこと (2026-12-02): `terraform validate`、`helm template` で Alertmanager の設定とマウント、`amtool check-config` (v0.34.1)、pre-commit (trivy、tflint を含む)。
- 【未確認 (GKE で確かめる)】
  - KSA への直接の権限で、ESO が Secret Manager を読めるか。
  - Workload Identity の pool がない状態 (クラスタを作る前) でも、principal に権限を付けられるか。分からないので、クラスタの後に付ける (`depends_on`)。
  - Secret Manager の料金と無料枠 (公式の料金のページを読めなかった)。秘密の版は 1 つ、読む回数は 1 時間に 1 回なので、少額のはず。
- 2026-12-02 に GKE で確かめた:
  - ESO が、KSA に直接付けた権限だけで Secret Manager を読み、Secret を作った (GSA なし)。上の 1 つ目の未確認が片付いた。
  - Slack にアラートが届いた (Alertmanager の数値で送信の成功・失敗 0 を確かめた)。
  - 権限は、クラスタを作った後に付けた (`depends_on`) ので、pool がないときに付けられるかは未確認のまま。
- 【Alertmanager の通知を、アラートの名前と severity ごとに分ける】既定では全部が 1 つのメッセージにまとまり、page と ticket が混ざるとタイトルの severity が空になった。route に `group_by: [alertname, severity]` を足した。
