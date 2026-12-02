# ---------------------------------------------------------------
# Secret Manager の秘密 (フェーズ 3 のステップ 9、ADR 0014)
# ---------------------------------------------------------------
# クラスタの External Secrets Operator が読み、Kubernetes の Secret にする。
#
# 【Terraform は入れ物 (secret) だけを作り、値 (version) は作らない】
# 値を Terraform で書くと、state に平文で残る。値はユーザーが gcloud で入れる (手順は ADR 0014)。
# 【bootstrap に置く】本体はクラスタごと作っては消すので、そこに置くと destroy のたびに値を入れ直すことになる。
# 読む権限 (IAM) はクラスタと一緒に作り、一緒に消す (terraform/secrets.tf)。

# Alertmanager の通知先 (Slack の Incoming Webhook の URL)
resource "google_secret_manager_secret" "alertmanager_slack_webhook" {
  secret_id = "alertmanager-slack-webhook"

  # 値を東京リージョンにだけ置く (クラスタと同じリージョン、ADR 0001)
  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.this]
}
