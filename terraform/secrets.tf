# ---------------------------------------------------------------
# External Secrets Operator に、Secret Manager の秘密を読む権限を付ける (フェーズ 3 のステップ 9、ADR 0014)
# ---------------------------------------------------------------
# 【サービスアカウント (GSA) を作らず、Kubernetes の ServiceAccount に直接権限を付ける】
# Workload Identity Federation for GKE の「直接のアクセス」。鍵ファイルも、GSA との紐付けの annotation も要らない。
# Secret Manager は、この方式に制限がないサービスとして載っている (IAM の「Workload Identity Federation に対応したサービス」の表)。
#
# 秘密の入れ物は bootstrap (terraform/bootstrap/secrets.tf) にある。値は Terraform で扱わない。

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  # 【KSA の名前は gitops/apps/gke/external-secrets.yaml の serviceAccount.name と、namespace は destination と合わせる】
  external_secrets_principal = "principal://iam.googleapis.com/projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${var.project_id}.svc.id.goog/subject/ns/external-secrets/sa/external-secrets"
}

# 秘密ごとに、読む権限 (secretAccessor) だけを付ける (プロジェクト全体には付けない)
resource "google_secret_manager_secret_iam_member" "external_secrets_alertmanager_slack" {
  project   = var.project_id
  secret_id = "alertmanager-slack-webhook"
  role      = "roles/secretmanager.secretAccessor"
  member    = local.external_secrets_principal

  # 【Workload Identity の pool (<プロジェクト ID>.svc.id.goog) は、クラスタで Workload Identity を有効にすると使えるようになる】
  # pool がない状態で権限を付けられるかは未確認なので、クラスタの後に作る
  depends_on = [google_container_cluster.this]
}
