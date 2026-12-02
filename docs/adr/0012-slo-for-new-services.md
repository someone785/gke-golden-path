# ADR 0012: 新しいサービスの SLO・アラート・ダッシュボードは、同梱の監視の部品に自動で乗せる

- 状態: 決定
- 日付: 2026-12-02

## 背景
- 「このプロジェクトで示したいこと」の 5: ダッシュボードと SLO・アラートが自動で付く。
- フェーズ 2 で、checkout の SLO を Sloth の CLI で Prometheus のルールにし、OTel Demo に同梱の Prometheus に values で渡した (ADR 0006)。SLI は同梱の OTel Collector の span_metrics。
- CLAUDE.md: 監視は、同梱の部品と自分で足す部品の役割を重ねない。足す前に、同梱のもので足りないかを確かめる。
- 自分のサービス (greeter、stargazer) は、まだトレースをどこにも送っていなかった (kind には Collector がない)。

## 選択肢
1. **SLO の定義をサービスごとに置き、`gen-slo-rules.sh` が全部を集めて、同梱の Prometheus の values に入れる**: 部品を足さない。生成物は Git に置き、CI で一致を検査する (ADR 0006 と同じ)。
2. Sloth の operator を入れ、サービスごとに `PrometheusServiceLevel` を置く: SLO の定義をサービスの overlay に置ける。しかし同梱の Prometheus は Prometheus Operator ではない (PrometheusRule を読まない) ので、operator と Prometheus を足すことになり、役割が重なる。
3. サービスに Prometheus のメトリクスの計装を足し、それで SLI を作る: span_metrics と役割が重なる。サービスのコードも増える。

ダッシュボード:
1. **同梱の Grafana のダッシュボードを使う**: `Demo Dashboard` と `Spanmetrics Demo Dashboard` は、span_metrics の `service_name` からサービスの一覧を作る (chart 0.42.6 の `grafana/provisioning/dashboards/` で確かめた)。トレースを送れば、新しいサービスが自動で出る。
2. サービスごとのダッシュボード (JSON) を雛形に入れる: 同梱のものと中身が重なる。

## 決定
- SLO・ダッシュボードとも 1 にする。
- 【SLO の定義の置き場所は `gitops/workloads/<名前>/slo/<名前>.sloth.yaml`】checkout (`gitops/workloads/otel-demo/slo/`) と同じ形にし、`gen-slo-rules.sh` は `gitops/workloads/*/slo/*.sloth.yaml` を集める。ApplicationSet は `overlays/*` しか見ないので、`slo/` はクラスタに入らない。
- 雛形 (`templates/service-go/gitops/slo/`) の SLO: prod の HTTP の server の span の成功率 99% (5xx を失敗とする)。アラートの名前は `<名前の先頭を大文字にしたもの>RequestsErrorBudgetBurn`。Runbook の雛形 (`templates/service-go/runbook.md`) から `docs/runbooks/<名前>.md` を作る。
- `scripts/new-service.sh` が SLO の定義と Runbook を作り、`gen-slo-rules.sh` を実行する。新しいサービスの PR には、生成し直したルールが入る。
- Deployment (base) で、トレースを OTel Demo の Collector (`otel-collector.otel-demo.svc.cluster.local:4318`、OTLP/HTTP) に送る。
- 【prod だけを数える】`OTEL_RESOURCE_ATTRIBUTES=k8s.namespace.name=<namespace>` (downward API) を付け、SLI を `k8s_namespace_name="<名前>-prod"` で絞る。同梱の Prometheus は、OTLP で受けた `k8s.namespace.name` をラベルにする (chart の `prometheus.server.otlp.promote_resource_attributes`)。

## 結果
- 新しいサービスは、作った時点で SLO・アラート・Runbook を持ち、トレースを送ればダッシュボードに出る。監視の部品は増えない。
- 【SLO を直したら `gen-slo-rules.sh` を実行する】しないと CI (`--check`) が落ちる。
- 【自分のサービスの SLO を直すと、OTel Demo の values のファイルも変わる】Prometheus の再読み込み (configmapReload) で反映される。
- 【kind には Collector がない】名前を引けずにトレースが捨てられるだけで、サービスは動く。SLO とダッシュボードの確認は GKE で行う。
- 【未確認 (GKE で確かめる)】
  - span_metrics のメトリクスに、resource の属性 `k8s.namespace.name` が残り、Prometheus で `k8s_namespace_name` のラベルになるか (なければ SLI が空になり、アラートが鳴らない)。
  - `span_kind` の値が `SPAN_KIND_SERVER` か (`status_code="STATUS_CODE_ERROR"` はフェーズ 2 で確かめた形に合わせた)。
  - 新しいサービスが、同梱の Grafana のダッシュボードの service の一覧に出るか。
- 2026-12-02 に GKE で確かめた (上の未確認が片付いた): stargazer-prod へのリクエストで、span_metrics に `k8s_namespace_name="stargazer-prod"` と `span_kind="SPAN_KIND_SERVER"` が付いた。400 は `STATUS_CODE_UNSET` で失敗に数えない。同梱の Grafana の `Demo Dashboard` の service の一覧に、`stargazer` が自動で出た。
- 【エラーが 1 件もないうちは SLO の値が空】エラーの数の系列がないため。エラーが起きれば値が出て、アラートも働く。
