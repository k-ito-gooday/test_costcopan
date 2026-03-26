"""FastAPI 用の API 設計書（OpenAPI/Swagger HTML）を生成するスクリプト。"""
from __future__ import annotations

import argparse
import importlib
import json
import logging
from pathlib import Path
from typing import Any

try:
    from fastapi import FastAPI
except ModuleNotFoundError:  # FastAPI 非導入プロジェクトを考慮
    FastAPI = None  # type: ignore[assignment]

LOGGER = logging.getLogger("generate_api_docs")

# Swagger UI 公式 CDN（ https://fastapi.tiangolo.com/ ）をベースにしたテンプレート
SWAGGER_TEMPLATE = """<!DOCTYPE html>
<html lang="ja">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>FastAPI API ドキュメント</title>
    <link
      rel="stylesheet"
      href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css"
    />
    <style>
      :root {{
        color-scheme: light;
        --gd-primary: #f97316;
        --gd-primary-strong: #ea580c;
        --gd-surface: #ffffff;
        --gd-bg: #f8fafc;
        --gd-border: #f97316;
        --gd-text: #0f172a;
        --gd-subtext: #475569;
      }}
      * {{
        box-sizing: border-box;
      }}
      body {{
        margin: 0;
        background: var(--gd-bg);
        color: var(--gd-text);
        font-family: 'Segoe UI', 'Noto Sans JP', sans-serif;
      }}
      header {{
        padding: 20px 24px;
        border-bottom: 3px solid var(--gd-border);
        background: var(--gd-surface);
      }}
      header h1 {{
        margin: 0;
        font-size: 20px;
        font-weight: 700;
        color: var(--gd-text);
      }}
      header p {{
        margin: 6px 0 0;
        color: var(--gd-subtext);
      }}
      main {{
        padding: 20px;
        max-width: 1200px;
        margin: 0 auto 32px;
      }}
      .panel {{
        background: var(--gd-surface);
        border: 1.5px solid var(--gd-border);
        border-radius: 12px;
        padding: 18px;
        margin-bottom: 16px;
        box-shadow: 0 10px 25px -15px rgb(15 23 42 / 0.25);
      }}
      .panel-header {{
        display: flex;
        justify-content: space-between;
        align-items: center;
        font-weight: 700;
        font-size: 15px;
        margin-bottom: 10px;
        color: var(--gd-text);
      }}
      .info-grid {{
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
        gap: 10px;
      }}
      .info-item {{
        background: #fff7ed;
        border: 1px solid #fed7aa;
        border-radius: 10px;
        padding: 10px 12px;
      }}
      .info-item.wide {{
        grid-column: 1 / -1;
      }}
      .info-item.description {{
        line-height: 1.6;
      }}
      .info-item .label {{
        font-size: 12px;
        color: #c2410c;
        letter-spacing: 0.4px;
      }}
      .info-item .value {{
        margin-top: 4px;
        font-weight: 700;
        color: var(--gd-text);
        word-break: break-word;
      }}
      .endpoint-card {{
        background: var(--gd-surface);
        border: 1px solid #fed7aa;
        border-radius: 12px;
        padding: 12px;
        margin-bottom: 10px;
      }}
      .badge {{
        padding: 4px 8px;
        border-radius: 999px;
        font-size: 12px;
        font-weight: 700;
        text-transform: uppercase;
      }}
      .badge-get {{ background: #ecfdf3; color: #16a34a; border: 1px solid #bbf7d0; }}
      .badge-post {{ background: #fff7ed; color: #c2410c; border: 1px solid #fdba74; }}
      .badge-put {{ background: #fefce8; color: #ca8a04; border: 1px solid #fef08a; }}
      .badge-delete {{ background: #fef2f2; color: #dc2626; border: 1px solid #fecdd3; }}
      .badge-default {{ background: #e0f2fe; color: #0284c7; border: 1px solid #bae6fd; }}
      .path {{
        font-family: 'JetBrains Mono', 'SFMono-Regular', ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, 'Liberation Mono', 'Courier New', monospace;
        color: var(--gd-primary-strong);
      }}
      .summary {{ color: var(--gd-text); font-weight: 600; }}
      .subtext {{ color: var(--gd-subtext); font-size: 13px; margin-top: 4px; }}
      .pill-group {{ display: flex; flex-wrap: wrap; gap: 6px; }}
      .pill {{ background: #fff7ed; border: 1px solid #fdba74; color: var(--gd-text); padding: 4px 8px; border-radius: 8px; font-size: 12px; }}
      .endpoint-main {{ display: grid; grid-template-columns: 1fr; gap: 6px; align-items: center; }}
      @media (min-width: 720px) {{
        .endpoint-main {{ grid-template-columns: auto 1fr; }}
      }}
      .endpoint-head {{ display: inline-flex; flex-wrap: wrap; gap: 8px; align-items: center; }}
      .endpoint-meta {{ display: flex; flex-wrap: wrap; gap: 12px; align-items: center; margin-top: 10px; }}
      .meta-block {{ display: inline-flex; flex-wrap: wrap; align-items: center; gap: 6px; padding: 8px 10px; background: #fff7ed; border: 1px solid #fed7aa; border-radius: 10px; }}
      .meta-label {{ font-size: 12px; font-weight: 700; color: #9a3412; letter-spacing: 0.2px; }}
      .schema-item {{
        background: var(--gd-surface);
        border: 1px dashed var(--gd-border);
        border-radius: 10px;
        padding: 10px;
        margin-bottom: 8px;
      }}
      .schema-meta {{ display: flex; flex-wrap: wrap; gap: 12px; align-items: center; margin-top: 10px; }}
      .meta-link a {{
        color: var(--gd-primary-strong);
        text-decoration: none;
        font-weight: 700;
      }}
      .meta-link a:hover {{
        text-decoration: underline;
      }}
      #swagger-ui {{
        background: #ffffff;
        border: 1px solid #e2e8f0;
        border-radius: 12px;
        box-shadow: 0 16px 35px -18px rgb(15 23 42 / 0.2);
        padding-bottom: 10px;
      }}
    </style>
  </head>
  <body>
    <header>
      <h1>FastAPI API ドキュメント（自動生成）</h1>
    </header>
    <main>
      <section class="panel">
        <div class="panel-header">
          <span>API概要</span>
        </div>
        <div class="info-grid" id="api-summary"></div>
      </section>
      <section class="panel">
        <div class="panel-header">エンドポイント一覧</div>
        <div id="endpoint-list"></div>
      </section>
      <section class="panel">
        <div class="panel-header">スキーマ一覧</div>
        <div id="schema-list"></div>
      </section>
      <section class="panel">
        <div class="panel-header">Swagger UI</div>
        <div id="swagger-ui"></div>
      </section>
    </main>
    <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
    <script>
      const spec = {spec_json};

      const METHOD_BADGE_CLASS = {{
        get: 'badge-get',
        post: 'badge-post',
        put: 'badge-put',
        delete: 'badge-delete',
      }};

      function createElement(tag, className, text) {{
        const el = document.createElement(tag);
        if (className) {{
          el.className = className;
        }}
        if (text) {{
          el.textContent = text;
        }}
        return el;
      }}

      function renderSummary() {{
        const summary = document.getElementById('api-summary');
        if (!summary) return;
        const info = spec.info || {{}};
        const server = (spec.servers && spec.servers[0] && spec.servers[0].url) || '';

        const addSummaryItem = (labelText, valueText, extraClass = '') => {{
          if (!valueText) return;
          const item = createElement('div', 'info-item');
          if (extraClass) {{
            extraClass.split(' ').forEach((cls) => cls && item.classList.add(cls));
          }}
          const label = createElement('div', 'label', labelText);
          const value = createElement('div', 'value', valueText);
          item.appendChild(label);
          item.appendChild(value);
          summary.appendChild(item);
        }};

        addSummaryItem('タイトル', info.title || '未設定');
        addSummaryItem('説明', info.description || '未設定', 'wide description');
        if (server) {{
          addSummaryItem('サーバ', server);
        }}
      }}

      function renderEndpoints() {{
        const container = document.getElementById('endpoint-list');
        if (!container) return;
        if (!spec.paths || Object.keys(spec.paths).length === 0) {{
          container.textContent = 'エンドポイントが定義されていません。';
          return;
        }}
        Object.entries(spec.paths).forEach(([path, methods]) => {{
          Object.entries(methods).forEach(([method, detail]) => {{
            const card = createElement('div', 'endpoint-card');
            const mainRow = createElement('div', 'endpoint-main');
            const head = createElement('div', 'endpoint-head');
            const badge = createElement(
              'span',
              ['badge', METHOD_BADGE_CLASS[method] || 'badge-default'].join(' '),
              method.toUpperCase()
            );
            const pathEl = createElement('span', 'path', path);
            head.appendChild(badge);
            head.appendChild(pathEl);
            const summary = createElement('div', 'summary', detail.summary || 'サマリ未設定');
            mainRow.appendChild(head);
            mainRow.appendChild(summary);
            card.appendChild(mainRow);

            const requiredParams = (detail.parameters || []).filter((p) => p.required).map((p) => p.name);
            const responseCodes = detail.responses ? Object.keys(detail.responses) : [];
            const metaRow = createElement('div', 'endpoint-meta');
            // 横並びのメタ情報ブロックでパラメータやレスポンスを視覚的に整理する
            if (requiredParams.length > 0) {{
              const paramsBlock = createElement('div', 'meta-block');
              paramsBlock.appendChild(createElement('span', 'meta-label', '必須パラメータ'));
              const pills = createElement('div', 'pill-group');
              requiredParams.forEach((name) => pills.appendChild(createElement('span', 'pill', name)));
              paramsBlock.appendChild(pills);
              metaRow.appendChild(paramsBlock);
            }}
            if (responseCodes.length > 0) {{
              const respBlock = createElement('div', 'meta-block');
              respBlock.appendChild(createElement('span', 'meta-label', 'レスポンスコード'));
              const pills = createElement('div', 'pill-group');
              responseCodes.slice(0, 5).forEach((code) => pills.appendChild(createElement('span', 'pill', code)));
              respBlock.appendChild(pills);
              metaRow.appendChild(respBlock);
            }}
            if (metaRow.childElementCount > 0) {{
              card.appendChild(metaRow);
            }}

            container.appendChild(card);
          }});
        }});
      }}

      function renderSchemas() {{
        const container = document.getElementById('schema-list');
        if (!container) return;
        const schemas = (spec.components && spec.components.schemas) || null;
        if (!schemas || Object.keys(schemas).length === 0) {{
          container.textContent = 'スキーマが定義されていません。';
          return;
        }}
        Object.entries(schemas).forEach(([name, schema]) => {{
          const item = createElement('div', 'schema-item');
          const title = createElement('div', 'summary', name);
          item.appendChild(title);

          const typeText = schema.type || (schema.enum ? 'enum' : 'object');
          const metaRow = createElement('div', 'schema-meta');
          // スキーマも横並びのメタブロックで型・必須項目を整理する
          const typeBlock = createElement('div', 'meta-block');
          typeBlock.appendChild(createElement('span', 'meta-label', '型'));
          typeBlock.appendChild(createElement('span', 'pill', typeText));
          metaRow.appendChild(typeBlock);

          const requiredList = (schema.required || []).slice(0, 6);
          const requiredBlock = createElement('div', 'meta-block');
          requiredBlock.appendChild(createElement('span', 'meta-label', '必須プロパティ'));
          const reqPills = createElement('div', 'pill-group');
          if (requiredList.length > 0) {{
            requiredList.forEach((prop) => reqPills.appendChild(createElement('span', 'pill', prop)));
          }} else {{
            reqPills.appendChild(createElement('span', 'pill', 'なし'));
          }}
          requiredBlock.appendChild(reqPills);
          metaRow.appendChild(requiredBlock);

          item.appendChild(metaRow);

          container.appendChild(item);
        }});
      }}

      function renderSwagger() {{
        SwaggerUIBundle({{
          spec,
          dom_id: '#swagger-ui',
          deepLinking: true,
          presets: [SwaggerUIBundle.presets.apis],
        }});
      }}

      window.onload = () => {{
        renderSummary();
        renderEndpoints();
        renderSchemas();
        renderSwagger();
      }};
    </script>
  </body>
</html>
"""


def _resolve_fastapi_app(dotted_path: str) -> Any:
    """`module:attr` 形式から FastAPI アプリ候補を import する。"""
    if ":" not in dotted_path:
        raise ValueError("app モジュールは 'module:attribute' 形式で指定してください。")
    module_path, attr = dotted_path.split(":", maxsplit=1)
    module = importlib.import_module(module_path)
    return getattr(module, attr)


def generate_api_docs(app_path: str, output_dir: Path) -> bool:
    """
    FastAPI アプリから OpenAPI JSON と Swagger HTML を生成する。
    FastAPI がインストールされていない／対象アプリが FastAPI でない場合は False を返す。
    """
    if FastAPI is None:
        LOGGER.info("FastAPI が導入されていないため API ドキュメント生成をスキップします。")
        return False

    try:
        app_candidate = _resolve_fastapi_app(app_path)
    except Exception as exc:  # noqa: BLE001
        LOGGER.warning("アプリの import に失敗したため API ドキュメント生成をスキップします: %s", exc)
        return False

    if not isinstance(app_candidate, FastAPI):
        LOGGER.info("指定オブジェクトは FastAPI ではないため API ドキュメント生成をスキップします。")
        return False

    LOGGER.info("FastAPI アプリから OpenAPI スキーマを抽出します: app_path=%s", app_path)
    schema = app_candidate.openapi()

    output_dir.mkdir(parents=True, exist_ok=True)

    # Swagger UI に加え、概要/エンドポイント/スキーマ一覧を含む HTML を出力する
    html_path = output_dir / "index.html"
    html_path.write_text(
        SWAGGER_TEMPLATE.format(spec_json=json.dumps(schema, ensure_ascii=False)),
        encoding="utf-8",
    )
    LOGGER.info("Swagger UI HTML を出力しました: %s", html_path)
    return True


def main() -> None:
    """CLI エントリーポイント。GitHub Actions などから呼び出す想定。"""
    parser = argparse.ArgumentParser(description="FastAPI 用 API 設計書自動生成ツール")
    parser.add_argument(
        "--app",
        default="app.main:app",
        help="FastAPI インスタンスへの import パス（module:attribute）。既定は app.main:app",
    )
    parser.add_argument(
        "--output",
        default="docs/api",
        help="生成物を配置するディレクトリ。既定は docs/api",
    )
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s - %(message)s",
    )

    output_dir = Path(args.output)
    success = generate_api_docs(args.app, output_dir)

    if success:
        LOGGER.info("API 設計書の生成が完了しました。")
    else:
        LOGGER.info("API 設計書は生成されませんでした（FastAPI 非利用など）。")


if __name__ == "__main__":
    main()
