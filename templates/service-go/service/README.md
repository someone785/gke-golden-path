# __SERVICE__

ゴールデンパスのテンプレート (`templates/service-go/`) から作った HTTP の API (Go)。
作った直後は `GET /hello` だけを持つ。ここから自分の API に書き換える。

| 経路 | 内容 | トレース |
|---|---|---|
| `GET /hello?name=<名前>` | `{"message":"Hello, <名前>!"}` を返す。名前は 64 文字まで (超えると 400) | する (span の名前は `GET /hello`) |
| `GET /healthz` | `ok` を返す (Kubernetes のヘルスチェック用) | しない |

## 手元で動かす
```bash
go test -race ./...
go run .                      # http://localhost:8080/hello?name=Gopher
docker build -t __SERVICE__:dev .
docker run --rm -p 8080:8080 __SERVICE__:dev
```

## 最初から付いているもの (ゴールデンパス)
| 何が | どこで |
|---|---|
| テスト、脆弱性の検査 (trivy)、SBOM (Syft)、keyless 署名 (Cosign) | `.github/workflows/images.yml` (`services/` に置くだけで対象になる) |
| dev へのデプロイ | main にマージすると、CI が `gitops/workloads/__SERVICE__/overlays/dev` の digest を書き換え、ArgoCD が入れる |
| prod への昇格 | `scripts/promote.sh __SERVICE__` が PR を作る (最初の昇格で `overlays/prod` も作る) |
| 署名と方針の検査 | Kyverno (`gitops/platform/kyverno-policies/`) |
| SLO とアラート (prod の 5xx の割合、99%) | `gitops/workloads/__SERVICE__/slo/__SERVICE__.sloth.yaml` → `scripts/gen-slo-rules.sh` が同梱の Prometheus のルールにする。Runbook は `docs/runbooks/__SERVICE__.md` |
| ダッシュボード | OTel Demo に同梱の Grafana の `Demo Dashboard` / `Spanmetrics Demo Dashboard` で、service に `__SERVICE__` を選ぶ (トレースから自動で出る) |

## 環境変数
| 名前 | 既定 | 内容 |
|---|---|---|
| `PORT` | `8080` | 待ち受けるポート |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | (空) | トレースの送り先 (OTLP/HTTP)。空ならトレースを送らない。クラスタでは OTel Demo の Collector (Deployment で設定) |
| `OTEL_RESOURCE_ATTRIBUTES` | (空) | トレースに付ける属性。クラスタでは `k8s.namespace.name` (SLO で prod だけを数えるため) |
| `OTEL_SERVICE_NAME` | `__SERVICE__` | トレースに付けるサービス名 |

## 経路を足すときの注意
- 経路は `route(mux, "GET /パス", ハンドラー)` で登録する (`handler.go`)。span の名前が経路のパターンになり、SLO の式で使える。
- 【mux 全体を otelhttp で包まない】span の名前が実際の URL になり、span_metrics の系列が際限なく増える (テストの `TestSpanNames`)。
