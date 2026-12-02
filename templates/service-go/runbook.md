# Runbook: __SERVICE_CAMEL__RequestsErrorBudgetBurn

__SERVICE__ (prod) の HTTP のリクエストの失敗 (5xx) が増え、SLO のエラーバジェットを速く消費しているときに鳴るアラート。
ゴールデンパスのテンプレート (`templates/service-go/runbook.md`) から作った。**サービスに合わせて書き足す。**
アラートの定義は [__SERVICE__.sloth.yaml](../../gitops/workloads/__SERVICE__/slo/__SERVICE__.sloth.yaml)、仕組みは [ADR 0012](../adr/0012-slo-for-new-services.md)。

## 概要
| 項目 | 内容 |
|---|---|
| SLO | `__SERVICE__-prod` の HTTP の server の span の成功率 99% (30 日) |
| SLI | span_metrics の `traces_span_metrics_calls_total` のうち、`status_code="STATUS_CODE_ERROR"` の割合 (5xx が ERROR になる。4xx は数えない) |
| `severity=page` | 速い燃え方。すぐに対応する |
| `severity=ticket` | 遅い燃え方。営業時間内に対応する |

窓と閾値は checkout と同じ ([checkout の Runbook](checkout-place-order.md) の概要)。

## 1. 画面を開く
```bash
kubectl -n otel-demo port-forward svc/frontend-proxy 8080:8080   # Jaeger、Grafana
kubectl -n otel-demo port-forward svc/prometheus 9090:9090
```
- Grafana の `Demo Dashboard` で service に `__SERVICE__` を選ぶと、経路 (span の名前) ごとのリクエスト数・エラー数・時間が見られる。

## 2. 影響の大きさを確かめる
```bash
curl -sG http://localhost:9090/api/v1/query \
  --data-urlencode 'query=slo:sli_error:ratio_rate5m{sloth_service="__SERVICE__"}'
```
失敗している経路を並べる:
```bash
curl -sG http://localhost:9090/api/v1/query \
  --data-urlencode 'query=sort_desc(sum by (span_name) (rate(traces_span_metrics_calls_total{service_name="__SERVICE__",k8s_namespace_name="__SERVICE__-prod",status_code="STATUS_CODE_ERROR"}[5m])))'
```

## 3. 原因を探す
1. Jaeger で Service を `__SERVICE__`、Tags に `error=true` を入れて Find Traces。失敗した span の Tags と Logs を読む。
2. Pod を見る:
   ```bash
   kubectl -n __SERVICE__-prod get pods
   kubectl -n __SERVICE__-prod logs deploy/__SERVICE__ --tail=100
   ```
3. 直前に prod へ昇格していないか: `git log --oneline -- gitops/workloads/__SERVICE__/overlays/prod`

## 4. 対応
- **直前の昇格が原因なら、昇格を戻す**: 昇格の PR を GitHub で revert してマージする。ArgoCD が前の digest に戻す。
- 【`kubectl` での直接の変更は一時的な対処だけにする】恒久的な直しは Git で行い、ArgoCD に反映させる。

## 5. 直ったことを確かめる
2. の 5 分の窓のエラー率が 0 に戻れば、対応は終わり。【page のアラートは、30 分の窓が下がるまで鳴り続ける】消えるのを待つ必要はない。

## 6. 後で行うこと
- [docs/postmortems/](../postmortems/) にポストモーテムを書く。
- この Runbook に、このサービスならではの原因と対応を書き足す。
