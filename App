"""
FinTel — Financial News & Market Intelligence
Professional Streamlit dashboard for Gold V4 PostgreSQL tables.

Expected project-root .env:
    FINTEL_PG_HOST=localhost
    FINTEL_PG_PORT=5432
    FINTEL_PG_DB=Fintel_new
    FINTEL_PG_USER=postgres
    FINTEL_PG_PASSWORD=your_password
    FINTEL_PG_SCHEMA=fintel_gold

Optional:
    FINTEL_PG_AUDIT_TABLE=schema.table
    FINTEL_REFRESH_SECONDS=30

Run from the project root:
    streamlit run app.py
"""

from __future__ import annotations

import os
from pathlib import Path
from datetime import datetime
from zoneinfo import ZoneInfo
from html import escape

import pandas as pd
import plotly.graph_objects as go
from plotly.subplots import make_subplots
import streamlit as st
from dotenv import load_dotenv

try:
    import psycopg
except ImportError:
    psycopg = None


# =============================================================================
# Configuration
# =============================================================================

st.set_page_config(
    page_title="FinTel | Market Intelligence",
    page_icon="📊",
    layout="wide",
    initial_sidebar_state="collapsed",
)

IST = ZoneInfo("Asia/Kolkata")
ROOT = Path(__file__).resolve().parent
ENV_PATH = ROOT / ".env"
load_dotenv(ENV_PATH, override=False)


def env(key: str, default: str = "") -> str:
    return os.getenv(key, default)


PG_HOST = env("FINTEL_PG_HOST", "localhost")
PG_PORT = int(env("FINTEL_PG_PORT", "5432"))
PG_DB = env("FINTEL_PG_DB", "Fintel_new")
PG_USER = env("FINTEL_PG_USER", "postgres")
PG_PASSWORD = env("FINTEL_PG_PASSWORD", "")
PG_SCHEMA = env("FINTEL_PG_SCHEMA", "fintel_gold")
REFRESH_SECONDS = max(10, int(env("FINTEL_REFRESH_SECONDS", "30")))

if not PG_SCHEMA.replace("_", "").isalnum():
    st.error("Invalid FINTEL_PG_SCHEMA. Use only letters, numbers and underscores.")
    st.stop()


# =============================================================================
# Design system
# =============================================================================

st.markdown(
    """
    <style>
    @import url('https://fonts.googleapis.com/css2?family=DM+Sans:wght@400;500;600;700&family=Manrope:wght@500;600;700;800&display=swap');

    :root {
        --navy: #10243A;
        --navy-2: #173B5B;
        --blue: #2563EB;
        --ink: #172B43;
        --muted: #687B91;
        --line: #E4EAF1;
        --canvas: #F4F7FB;
        --surface: #FFFFFF;
        --green: #16845B;
        --red: #C64F55;
        --amber: #A66A13;
    }

    html, body, [class*="css"] {
        font-family: 'DM Sans', sans-serif;
        color: var(--ink);
    }
    .stApp { background: var(--canvas); }
    [data-testid="stHeader"] { background: transparent; }
    #MainMenu, footer { visibility: hidden; }
    [data-testid="stSidebar"], [data-testid="stSidebarCollapsedControl"] { display: none; }
    .block-container {
        max-width: 1600px;
        padding: 1.25rem 2rem 2.5rem !important;
    }

    .hero {
        background: linear-gradient(115deg, #10243A 0%, #17466A 65%, #1D647A 100%);
        color: #FFFFFF;
        border-radius: 16px;
        padding: 22px 26px;
        min-height: 122px;
        box-shadow: 0 10px 28px rgba(16, 36, 58, .12);
        position: relative;
        overflow: hidden;
    }
    .hero:after {
        content: "";
        position: absolute;
        width: 250px;
        height: 250px;
        right: -85px;
        top: -145px;
        border-radius: 50%;
        background: rgba(255,255,255,.055);
    }
    .brand {
        font-family: 'Manrope', sans-serif;
        font-size: 31px;
        line-height: 1.05;
        font-weight: 800;
        letter-spacing: -.7px;
    }
    .brand-sub {
        margin-top: 8px;
        color: #C5D8E8;
        font-size: 11px;
        font-weight: 700;
        letter-spacing: 1.15px;
    }
    .hero-meta {
        text-align: right;
        position: relative;
        z-index: 1;
        padding-top: 5px;
    }
    .hero-status {
        font-size: 12px;
        font-weight: 800;
        letter-spacing: .5px;
        color: #D6F5E5;
    }
    .hero-time {
        color: #D2E0EC;
        font-size: 11px;
        margin-top: 7px;
        line-height: 1.6;
    }
    .eyebrow {
        color: #72849A;
        font-size: 10px;
        font-weight: 800;
        letter-spacing: 1.1px;
        text-transform: uppercase;
        margin: 18px 0 9px;
    }
    .section-title {
        color: var(--ink);
        font-family: 'Manrope', sans-serif;
        font-size: 17px;
        font-weight: 800;
        margin: 0;
    }
    .section-subtitle {
        color: var(--muted);
        font-size: 11px;
        margin-top: 4px;
        margin-bottom: 12px;
    }
    .metric-card {
        background: var(--surface);
        border: 1px solid var(--line);
        border-radius: 13px;
        padding: 15px 16px 13px;
        min-height: 112px;
        box-shadow: 0 3px 12px rgba(23,43,67,.035);
        border-top: 3px solid #DCE7F4;
    }
    .metric-label {
        color: #71839A;
        font-size: 10px;
        font-weight: 800;
        letter-spacing: .7px;
        text-transform: uppercase;
    }
    .metric-value {
        color: var(--ink);
        font-family: 'Manrope', sans-serif;
        font-size: 27px;
        font-weight: 800;
        line-height: 1.2;
        margin-top: 8px;
    }
    .metric-note {
        color: #8796A8;
        font-size: 10px;
        margin-top: 5px;
        line-height: 1.35;
    }
    .panel {
        background: #FFFFFF;
        border: 1px solid var(--line);
        border-radius: 14px;
        padding: 17px 18px;
        box-shadow: 0 4px 15px rgba(23,43,67,.035);
        margin-bottom: 12px;
    }
    .news-row {
        padding: 11px 1px;
        border-bottom: 1px solid #EDF1F6;
    }
    .news-row:last-child { border-bottom: 0; }
    .news-title {
        color: #243950;
        font-size: 13px;
        line-height: 1.45;
        font-weight: 700;
    }
    .news-meta {
        color: #8291A3;
        font-size: 10px;
        margin-top: 5px;
    }
    .tag {
        display: inline-block;
        border-radius: 20px;
        padding: 3px 8px;
        font-size: 9px;
        font-weight: 800;
        margin-left: 5px;
    }
    .tag-positive { color: #13744F; background: #E7F5EE; }
    .tag-negative { color: #AE4148; background: #FBECEE; }
    .tag-neutral { color: #65758A; background: #EDF1F5; }
    .notice {
        background: #F7FAFD;
        border: 1px solid #E5ECF4;
        border-radius: 10px;
        color: #60748A;
        padding: 10px 12px;
        font-size: 11px;
        line-height: 1.5;
    }
    .status-chip {
        display: inline-block;
        padding: 5px 9px;
        border-radius: 20px;
        background: #EAF5EF;
        color: #18764F;
        font-size: 10px;
        font-weight: 800;
    }
    [data-testid="stButton"] button {
        border-radius: 9px;
        border: 1px solid #DCE5EF;
        min-height: 39px;
        font-weight: 700;
        color: #29445F;
        background: #FFFFFF;
    }
    [data-testid="stButton"] button:hover {
        border-color: #9BB5D0;
        color: #17466A;
        background: #F8FBFE;
    }
    [data-testid="stSelectbox"] label,
    [data-testid="stDateInput"] label {
        color: #63778E;
        font-size: 11px;
        font-weight: 700;
    }
    [data-testid="stSelectbox"] > div > div,
    [data-testid="stDateInput"] > div > div {
        border-radius: 9px;
        border-color: #DCE5EF;
        background: #FFFFFF;
    }
    [data-testid="stTabs"] button {
        font-size: 13px;
        font-weight: 700;
    }
    [data-testid="stDataFrame"] {
        border: 1px solid #E8EDF3;
        border-radius: 10px;
        overflow: hidden;
    }
    [data-testid="stDataFrame"] * { font-size: 12px !important; }
    [data-testid="stExpander"] {
        border: 1px solid var(--line);
        border-radius: 11px;
        background: #FFFFFF;
    }
    .footnote {
        color: #8998A9;
        font-size: 10px;
        line-height: 1.5;
        margin-top: 6px;
    }
    </style>
    """,
    unsafe_allow_html=True,
)


# =============================================================================
# Database access and data normalization
# =============================================================================

def quote_identifier(value: str) -> str:
    """Safely quote a PostgreSQL identifier."""
    return '"' + value.replace('"', '""') + '"'


def table(name: str) -> str:
    return f"{quote_identifier(PG_SCHEMA)}.{quote_identifier(name)}"


def get_connection():
    if psycopg is None:
        raise RuntimeError(
            "psycopg is not installed. Run: pip install 'psycopg[binary]>=3.2,<4'"
        )
    if not PG_PASSWORD:
        raise RuntimeError(
            "FINTEL_PG_PASSWORD is missing. Check the project-root .env file."
        )
    return psycopg.connect(
        host=PG_HOST,
        port=PG_PORT,
        dbname=PG_DB,
        user=PG_USER,
        password=PG_PASSWORD,
        connect_timeout=8,
        options="-c timezone=Asia/Kolkata",
    )


@st.cache_data(ttl=15, show_spinner=False)
def read_sql(query: str, params: tuple = ()) -> pd.DataFrame:
    with get_connection() as conn:
        return pd.read_sql_query(query, conn, params=params)


def to_ist(value):
    if pd.isna(value):
        return pd.NaT
    timestamp = pd.Timestamp(value)
    if timestamp.tzinfo is None:
        return timestamp.tz_localize(IST)
    return timestamp.tz_convert(IST)


TIME_COLUMNS = (
    "published_at", "processed_at", "window_start", "window_end",
    "computed_at", "latest_news_time", "created_at", "started_at",
    "completed_at",
)

NUMERIC_COLUMNS = (
    "price_first", "price_last", "price_high", "price_low",
    "price_change_pct", "day_change_pct", "avg_sentiment",
    "sentiment_score", "tick_count",
)


def normalize_frame(df: pd.DataFrame) -> pd.DataFrame:
    df = df.copy()
    for column in TIME_COLUMNS:
        if column in df.columns:
            df[column] = df[column].map(to_ist)
    for column in NUMERIC_COLUMNS:
        if column in df.columns:
            df[column] = pd.to_numeric(df[column], errors="coerce")
    if "symbol" in df.columns:
        df["symbol"] = df["symbol"].astype("string").str.upper()
    return df


@st.cache_data(ttl=15, show_spinner=False)
def load_table(name: str) -> pd.DataFrame:
    return normalize_frame(read_sql(f"SELECT * FROM {table(name)}"))


def fmt_time(value) -> str:
    if pd.isna(value):
        return "—"
    return pd.Timestamp(value).strftime("%d %b %Y, %H:%M:%S IST")


def fmt_window(start, end) -> str:
    if pd.isna(start) and pd.isna(end):
        return "—"
    return f"{fmt_time(start)} → {fmt_time(end)}"


def safe_number(value, digits=2, prefix="", suffix=""):
    if pd.isna(value):
        return "—"
    return f"{prefix}{float(value):,.{digits}f}{suffix}"


def subset_by_symbol(frame: pd.DataFrame, symbol: str) -> pd.DataFrame:
    if not symbol or "symbol" not in frame.columns:
        return frame.copy()
    return frame[frame["symbol"].astype(str).str.upper() == symbol.upper()].copy()


# =============================================================================
# Reusable presentation components
# =============================================================================

def section_heading(title: str, subtitle: str = ""):
    st.markdown(
        f'<div class="section-title">{escape(title)}</div>'
        f'<div class="section-subtitle">{escape(subtitle)}</div>',
        unsafe_allow_html=True,
    )


def metric_cards(items):
    columns = st.columns(len(items), gap="small")
    for column, (label, value, note) in zip(columns, items):
        with column:
            st.markdown(
                f'<div class="metric-card">'
                f'<div class="metric-label">{escape(str(label))}</div>'
                f'<div class="metric-value">{escape(str(value))}</div>'
                f'<div class="metric-note">{escape(str(note))}</div>'
                f'</div>',
                unsafe_allow_html=True,
            )


def render_news_feed(frame: pd.DataFrame, height: int = 430):
    if frame.empty:
        st.info("No news records are available for this selection.")
        return
    if "published_at" in frame.columns:
        frame = frame.sort_values("published_at", ascending=False, na_position="last")
    required = {"headline", "sentiment", "symbol", "source", "published_at"}
    missing = required.difference(frame.columns)
    if missing:
        st.warning("News table is missing expected display columns: " + ", ".join(sorted(missing)))
        st.dataframe(frame, use_container_width=True, hide_index=True)
        return

    html_rows = []
    for row in frame.itertuples(index=False):
        sentiment = str(getattr(row, "sentiment", "Unknown"))
        normalized = sentiment.strip().lower()
        css_class = {
            "positive": "tag-positive",
            "negative": "tag-negative",
            "neutral": "tag-neutral",
        }.get(normalized, "tag-neutral")
        headline = escape(str(getattr(row, "headline", "Untitled article")))
        symbol = escape(str(getattr(row, "symbol", "—")))
        source = escape(str(getattr(row, "source", "Unknown source")))
        published = escape(fmt_time(getattr(row, "published_at", pd.NaT)))
        label = escape(sentiment.title())
        html_rows.append(
            f'<div class="news-row"><div class="news-title">{headline}</div>'
            f'<div class="news-meta">{symbol} &nbsp;·&nbsp; {source} &nbsp;·&nbsp; {published}'
            f'<span class="tag {css_class}">{label}</span></div></div>'
        )
    st.markdown(
        f'<div style="max-height:{int(height)}px;overflow-y:auto;padding-right:8px">'
        + "".join(html_rows) + "</div>",
        unsafe_allow_html=True,
    )


def chart_layout(fig, height=390):
    fig.update_layout(
        height=height,
        margin=dict(l=12, r=12, t=24, b=18),
        paper_bgcolor="white",
        plot_bgcolor="white",
        font=dict(family="DM Sans, sans-serif", size=11, color="#40546B"),
        legend=dict(orientation="h", y=1.12, x=0),
        hovermode="x unified",
    )
    fig.update_xaxes(
        showgrid=False,
        linecolor="#E5EBF2",
        tickfont=dict(size=10),
    )
    return fig


def render_market_chart(stock: pd.DataFrame, integrated: pd.DataFrame, symbol: str):
    if stock.empty and integrated.empty:
        st.info("No stock or integrated Gold windows are available for this selection.")
        return

    fig = make_subplots(specs=[[{"secondary_y": True}]])
    if not stock.empty and {"window_end", "price_last"}.issubset(stock.columns):
        stock = stock.sort_values("window_end")
        fig.add_trace(
            go.Scatter(
                x=stock["window_end"],
                y=stock["price_last"],
                name="Stock price",
                mode="lines",
                line=dict(color="#2563EB", width=2.5),
                connectgaps=False,
                hovertemplate="Time: %{x|%d %b %Y %H:%M}<br>Price: ₹%{y:.2f}<extra></extra>",
            ),
            secondary_y=False,
        )

    if not integrated.empty and {"window_end", "avg_sentiment"}.issubset(integrated.columns):
        integrated = integrated.sort_values("window_end")
        hover_text = (
            integrated["latest_headline"].fillna("No associated headline").astype(str)
            if "latest_headline" in integrated.columns
            else pd.Series([""] * len(integrated), index=integrated.index)
        )
        fig.add_trace(
            go.Scatter(
                x=integrated["window_end"],
                y=integrated["avg_sentiment"],
                name="Associated news sentiment",
                mode="lines+markers",
                marker=dict(size=5),
                line=dict(color="#D28A24", width=2),
                text=hover_text,
                hovertemplate="%{text}<br>Sentiment score: %{y:.3f}<extra></extra>",
                connectgaps=False,
            ),
            secondary_y=True,
        )

    fig.update_yaxes(title_text="Stock price (₹)", secondary_y=False, gridcolor="#E9EEF4")
    fig.update_yaxes(
        title_text="Sentiment score",
        secondary_y=True,
        range=[-1.05, 1.05],
        showgrid=False,
    )
    fig.update_xaxes(title_text="Window end (IST)", tickformat="%d %b %H:%M")
    chart_layout(fig, 410)
    st.plotly_chart(fig, use_container_width=True)

    st.markdown(
        '<div class="notice">Interpretation note: the sentiment series represents the '
        'stored news sentiment associated with Gold windows. It is descriptive context, '
        'not a forecast, causal explanation, or investment recommendation.</div>',
        unsafe_allow_html=True,
    )


# =============================================================================
# Audit discovery
# =============================================================================

AUDIT_ALIASES = {
    "audit_id": ("audit_id",),
    "run_id": ("run_id", "query_run_id"),
    "batch_id": ("batch_id", "microbatch_id", "micro_batch_id"),
    "status": ("status", "batch_status"),
    "input_tick_count": (
        "input_tick_count", "input_ticks", "tick_input_count",
        "ticks_processed", "tick_count",
    ),
    "input_news_count": (
        "input_news_count", "input_news", "news_input_count",
        "news_processed", "news_count",
    ),
    "late_records": (
        "late_records", "late_record_count", "late_count",
        "dropped_late_records",
    ),
    "started_at": ("started_at", "start_time", "batch_start_time"),
    "completed_at": ("completed_at", "end_time", "batch_end_time"),
    "duration": (
        "duration", "duration_ms", "duration_seconds",
        "duration_sec", "duration_s", "processing_duration_ms",
    ),
}


def discover_audit_table():
    metadata = read_sql(
        """
        SELECT table_schema, table_name, column_name
        FROM information_schema.columns
        WHERE table_schema NOT IN ('pg_catalog', 'information_schema')
          AND table_schema NOT LIKE 'pg_toast%'
        ORDER BY table_schema, table_name, ordinal_position
        """
    )
    if metadata.empty:
        return None, None, None

    override = env("FINTEL_PG_AUDIT_TABLE", "").strip()
    candidates = []
    for (schema_name, table_name), group in metadata.groupby(["table_schema", "table_name"]):
        columns = set(group["column_name"])
        mapping = {
            key: next((alias for alias in aliases if alias in columns), None)
            for key, aliases in AUDIT_ALIASES.items()
        }
        score = sum(value is not None for value in mapping.values())
        if override:
            if override not in (table_name, f"{schema_name}.{table_name}"):
                continue
        elif not (
            "audit" in table_name.lower()
            or (mapping["batch_id"] and mapping["run_id"] and mapping["status"])
        ):
            continue
        candidates.append((score, schema_name == PG_SCHEMA, schema_name, table_name, mapping))

    if not candidates:
        return None, None, None

    candidates.sort(key=lambda item: (item[0], item[1]), reverse=True)
    options = [f"{item[2]}.{item[3]}" for item in candidates]
    selected = st.selectbox("Audit source", options) if len(options) > 1 else options[0]
    chosen = candidates[options.index(selected)]
    _, _, schema_name, table_name, mapping = chosen
    query = (
        f"SELECT * FROM {quote_identifier(schema_name)}."
        f"{quote_identifier(table_name)}"
    )
    return normalize_frame(read_sql(query)), mapping, selected


def render_audit():
    try:
        raw, mapping, source = discover_audit_table()
    except Exception as exc:
        st.error(f"Unable to discover or read the audit source: {exc}")
        return

    if raw is None:
        st.warning(
            "No compatible audit table was discovered. If your audit table has a "
            "different name, set FINTEL_PG_AUDIT_TABLE=schema.table in .env."
        )
        return

    output = pd.DataFrame(index=raw.index)
    for target, source_column in mapping.items():
        output[target] = raw[source_column] if source_column else pd.NA

    for column in ("started_at", "completed_at"):
        if column in output:
            output[column] = output[column].map(to_ist)

    if not mapping["duration"]:
        output["duration"] = (
            output["completed_at"] - output["started_at"]
        ).dt.total_seconds()
        duration_unit = "seconds (derived)"
    elif mapping["duration"].endswith("_ms"):
        duration_unit = "ms"
    elif mapping["duration"].endswith(("_seconds", "_sec", "_s")):
        duration_unit = "seconds"
    else:
        duration_unit = "stored unit (schema-dependent)"

    tick_total = pd.to_numeric(output["input_tick_count"], errors="coerce").sum(min_count=1)
    news_total = pd.to_numeric(output["input_news_count"], errors="coerce").sum(min_count=1)
    metric_cards([
        ("RECORDED TICK INPUTS", f"{tick_total:,.0f}" if pd.notna(tick_total) else "—",
         "Sum of values recorded in audit rows"),
        ("RECORDED NEWS INPUTS", f"{news_total:,.0f}" if pd.notna(news_total) else "—",
         "Sum of values recorded in audit rows"),
        ("AUDIT ROWS", f"{len(output):,}", "Rows returned from selected audit source"),
    ])
    st.caption(
        f"Audit source: {source}. Input totals are recorded batch counts; they may "
        "include retries or unsuccessful batches and are not deduplicated event totals."
    )

    with st.container(border=True):
        section_heading("Pipeline execution history", "Recorded batch-level audit details · timestamps shown in IST")
        unmapped = [key for key, value in mapping.items() if value is None and key != "duration"]
        if unmapped:
            st.info("Fields not available in this audit schema: " + ", ".join(unmapped))

        output = output.sort_values("started_at", ascending=False, na_position="last")
        for column in ("started_at", "completed_at"):
            if column in output:
                output[column] = output[column].map(fmt_time)

        labels = {column: column.replace("_", " ").title() for column in output.columns}
        labels.update({
            "audit_id": "Audit ID",
            "run_id": "Run ID",
            "batch_id": "Batch ID",
            "duration": f"Duration ({duration_unit})",
        })
        st.dataframe(
            output.rename(columns=labels),
            hide_index=True,
            use_container_width=True,
            height=470,
        )


# =============================================================================
# Load data
# =============================================================================

try:
    with st.spinner("Connecting to FinTel Gold data..."):
        news_df = load_table("gold_news_sentiment")
        stock_df = load_table("gold_stock_metrics")
        integrated_df = load_table("gold_sentiment_price")
except Exception as exc:
    st.error("FinTel could not load its Gold V4 data from PostgreSQL.")
    st.code(str(exc))
    st.markdown(
        '<div class="notice">Check that PostgreSQL is running, the project-root '
        '.env values are correct, and the Gold V4 tables exist in the configured schema.</div>',
        unsafe_allow_html=True,
    )
    st.stop()


def latest_timestamp():
    candidates = []
    for frame, column in (
        (news_df, "processed_at"),
        (stock_df, "computed_at"),
        (integrated_df, "computed_at"),
    ):
        if column in frame.columns and frame[column].notna().any():
            candidates.append(frame[column].max())
    return max(candidates) if candidates else pd.NaT


latest_update = latest_timestamp()
symbols = sorted({
    str(value).upper()
    for frame in (news_df, stock_df, integrated_df)
    if "symbol" in frame.columns
    for value in frame["symbol"].dropna().unique()
})


# =============================================================================
# Header
# =============================================================================

header_left, header_right = st.columns([1.65, 1], vertical_alignment="center")
with header_left:
    st.markdown(
        """
        <div class="hero">
            <div class="brand">FinTel</div>
            <div class="brand-sub">FINANCIAL NEWS &amp; MARKET INTELLIGENCE</div>
        </div>
        """,
        unsafe_allow_html=True,
    )
with header_right:
    st.markdown(
        f"""
        <div class="hero">
            <div class="hero-meta">
                <div class="hero-status">● DATABASE CONNECTED</div>
                <div class="hero-time">
                    Gold data updated: {escape(fmt_time(latest_update))}<br>
                    Dashboard viewed: {escape(fmt_time(datetime.now(IST)))}
                </div>
            </div>
        </div>
        """,
        unsafe_allow_html=True,
    )

control_left, control_mid, control_right = st.columns([1, 2, 3], vertical_alignment="center")
with control_left:
    if st.button("↻ Refresh data", use_container_width=True):
        st.cache_data.clear()
        st.rerun()
with control_mid:
    st.markdown(
        f'<span class="status-chip">GOLD V4 · {REFRESH_SECONDS}s cache window</span>',
        unsafe_allow_html=True,
    )
with control_right:
    st.markdown(
        '<div style="text-align:right;color:#8291A3;font-size:10px;padding-top:7px">'
        'Five-minute Gold aggregation · All displayed times in India Standard Time</div>',
        unsafe_allow_html=True,
    )

st.markdown(
    '<div class="notice">Data transparency: this dashboard displays records stored in '
    'the FinTel Gold PostgreSQL tables. The refresh button reloads the stored data; '
    'it does not itself trigger market-data ingestion or guarantee exchange-real-time prices.</div>',
    unsafe_allow_html=True,
)


# =============================================================================
# Main navigation
# =============================================================================

dashboard_tab, analytics_tab, audit_tab = st.tabs(
    ["Overview", "Market & News Analytics", "Pipeline Audit"]
)


# -----------------------------------------------------------------------------
# Overview
# -----------------------------------------------------------------------------

with dashboard_tab:
    selected_symbol = st.selectbox(
        "Company / ticker",
        ["ALL"] + symbols,
        format_func=lambda value: "All companies" if value == "ALL" else value,
        key="overview_symbol",
    )
    selected = "" if selected_symbol == "ALL" else selected_symbol

    current_news = subset_by_symbol(news_df, selected)
    current_stock = subset_by_symbol(stock_df, selected)
    current_integrated = subset_by_symbol(integrated_df, selected)

    if "sentiment" in current_news.columns:
        labels = current_news["sentiment"].fillna("").astype(str).str.strip().str.lower()
    else:
        labels = pd.Series(dtype="string")

    positive_count = int((labels == "positive").sum())
    negative_count = int((labels == "negative").sum())
    neutral_count = int((labels == "neutral").sum())

    latest_stock = current_stock.sort_values("window_end") if (
        not current_stock.empty and "window_end" in current_stock.columns
    ) else current_stock
    latest_price = (
        latest_stock.drop_duplicates("symbol", keep="last")
        if not latest_stock.empty and "symbol" in latest_stock.columns
        else latest_stock
    )

    metric_cards([
        ("NEWS RECORDS", f"{len(current_news):,}", "Article-symbol records in selected scope"),
        ("TICKERS", str(current_stock["symbol"].nunique()) if "symbol" in current_stock else "—",
         "Companies with stored stock windows"),
        ("POSITIVE", f"{positive_count:,}", "FinBERT article labels"),
        ("NEGATIVE", f"{negative_count:,}", "FinBERT article labels"),
        ("NEUTRAL", f"{neutral_count:,}", "FinBERT article labels"),
    ])

    left, right = st.columns([1.05, 1.35], gap="medium")
    with left:
        with st.container(border=True):
            section_heading("Latest financial news", "Stored article records · newest publication time first")
            render_news_feed(current_news, height=455)

    with right:
        with st.container(border=True):
            section_heading("Market snapshot", "Most recent available Gold stock window per ticker")
            expected = [
                "symbol", "price_last", "price_change_pct",
                "day_change_pct", "tick_count", "window_end",
            ]
            if latest_price.empty:
                st.info("No stock metrics are available for this selection.")
            else:
                available = [column for column in expected if column in latest_price.columns]
                view = latest_price[available].copy()
                if "window_end" in view:
                    view["window_end"] = view["window_end"].map(fmt_time)
                rename = {
                    "symbol": "Ticker",
                    "price_last": "Last price (₹)",
                    "price_change_pct": "Window change (%)",
                    "day_change_pct": "Day change (%)",
                    "tick_count": "Ticks in window",
                    "window_end": "Window end (IST)",
                }
                view = view.rename(columns=rename)
                config = {}
                if "Last price (₹)" in view:
                    config["Last price (₹)"] = st.column_config.NumberColumn(format="₹ %.2f")
                for col in ("Window change (%)", "Day change (%)"):
                    if col in view:
                        config[col] = st.column_config.NumberColumn(format="%.3f%%")
                st.dataframe(
                    view.sort_values("Ticker") if "Ticker" in view else view,
                    hide_index=True,
                    use_container_width=True,
                    height=455,
                    column_config=config,
                )

    left, right = st.columns(2, gap="medium")
    with left:
        with st.container(border=True):
            section_heading("News sentiment distribution", "Classification counts for the selected article-symbol records")
            sentiment_values = [positive_count, negative_count, neutral_count]
            if sum(sentiment_values):
                figure = go.Figure(
                    go.Pie(
                        labels=["Positive", "Negative", "Neutral"],
                        values=sentiment_values,
                        hole=0.68,
                        sort=False,
                        marker=dict(colors=["#16845B", "#C64F55", "#8795A7"]),
                        textinfo="label+percent",
                        hovertemplate="%{label}: %{value:,}<br>%{percent}<extra></extra>",
                    )
                )
                figure.update_layout(
                    height=285,
                    margin=dict(l=8, r=8, t=8, b=8),
                    paper_bgcolor="white",
                    font=dict(family="DM Sans", size=11, color="#40546B"),
                    showlegend=False,
                    annotations=[dict(
                        text=f"<b>{sum(sentiment_values):,}</b><br><span style='font-size:10px'>classified</span>",
                        x=.5, y=.5, showarrow=False, font=dict(size=17, color="#172B43"),
                    )],
                )
                st.plotly_chart(figure, use_container_width=True)
            else:
                st.info("No classified sentiment records are available.")

    with right:
        with st.container(border=True):
            section_heading("Notable news", "Top five records by absolute FinBERT sentiment score")
            if "sentiment_score" in current_news.columns:
                notable = current_news.assign(
                    _strength=pd.to_numeric(current_news["sentiment_score"], errors="coerce").abs()
                ).nlargest(5, "_strength")
                render_news_feed(notable, height=285)
            else:
                st.info("The news table does not contain a sentiment_score field.")

    if not current_integrated.empty and "alert_flag" in current_integrated.columns:
        flagged = current_integrated[
            current_integrated["alert_flag"].astype(str).str.lower().isin(["true", "1", "t"])
        ]
        with st.expander(f"Gold alert records ({len(flagged):,})", expanded=False):
            display_cols = [
                column for column in
                ("symbol", "window_end", "latest_headline", "alert_reason")
                if column in flagged.columns
            ]
            if flagged.empty:
                st.caption("No rows are currently flagged in the selected scope.")
            else:
                alert_view = flagged[display_cols].copy()
                if "window_end" in alert_view:
                    alert_view["window_end"] = alert_view["window_end"].map(fmt_time)
                st.dataframe(alert_view, hide_index=True, use_container_width=True)

    st.markdown(
        '<div class="footnote">Sentiment labels are model-generated classifications of '
        'news text. They may be imperfect and should be interpreted alongside the '
        'underlying article and other market information.</div>',
        unsafe_allow_html=True,
    )


# -----------------------------------------------------------------------------
# Market and news analytics
# -----------------------------------------------------------------------------

with analytics_tab:
    analytics_symbol = st.selectbox(
        "Ticker for historical analysis",
        [""] + symbols,
        format_func=lambda value: value if value else "Choose a company",
        key="analytics_symbol",
    )

    if not analytics_symbol:
        st.markdown(
            '<div class="notice">Select a ticker to inspect its stored price windows, '
            'associated news sentiment and article-level model output.</div>',
            unsafe_allow_html=True,
        )
        analytics_stock = stock_df.iloc[0:0].copy()
        analytics_integrated = integrated_df.iloc[0:0].copy()
        analytics_news = news_df.iloc[0:0].copy()
    else:
        analytics_stock = subset_by_symbol(stock_df, analytics_symbol)
        analytics_integrated = subset_by_symbol(integrated_df, analytics_symbol)
        analytics_news = subset_by_symbol(news_df, analytics_symbol)

    with st.container(border=True):
        section_heading(
            "Price and associated news sentiment",
            "Blue: stock price · Amber: stored news sentiment · common five-minute Gold timeline",
        )
        render_market_chart(analytics_stock, analytics_integrated, analytics_symbol)

    with st.container(border=True):
        section_heading(
            "Integrated Gold windows",
            "One row per joined stock window; repeated headlines may reflect the Gold carry-forward logic",
        )
        required = [
            "latest_headline", "latest_sentiment_label", "avg_sentiment",
            "price_last", "price_change_pct", "latest_news_time",
            "window_start", "window_end", "computed_at",
        ]
        available = [column for column in required if column in analytics_integrated.columns]
        if analytics_integrated.empty or not available:
            st.info("No integrated Gold records are available for this ticker.")
        else:
            view = analytics_integrated.sort_values(
                "window_end", ascending=False, na_position="last"
            )[available].copy()
            if {"window_start", "window_end"}.issubset(view.columns):
                view["Processed window (IST)"] = [
                    fmt_window(start, end)
                    for start, end in zip(view["window_start"], view["window_end"])
                ]
                view = view.drop(columns=["window_start", "window_end"])
            for column in ("latest_news_time", "computed_at"):
                if column in view:
                    view[column] = view[column].map(fmt_time)
            view = view.rename(columns={
                "latest_headline": "Associated news",
                "latest_sentiment_label": "Sentiment label",
                "avg_sentiment": "Average sentiment score",
                "price_last": "Price (₹)",
                "price_change_pct": "Window change (%)",
                "latest_news_time": "News publication time (IST)",
                "computed_at": "Gold computed at (IST)",
            })
            st.dataframe(
                view,
                hide_index=True,
                use_container_width=True,
                height=390,
                column_config={
                    "Associated news": st.column_config.TextColumn(width="large"),
                    "Processed window (IST)": st.column_config.TextColumn(width="large"),
                    "Price (₹)": st.column_config.NumberColumn(format="₹ %.2f"),
                    "Average sentiment score": st.column_config.NumberColumn(format="%.3f"),
                    "Window change (%)": st.column_config.NumberColumn(format="%.3f%%"),
                },
            )

    with st.container(border=True):
        section_heading(
            "Article-level sentiment output",
            "FinBERT classifications for individual news records in the selected ticker scope",
        )
        render_news_feed(analytics_news, height=420)


# -----------------------------------------------------------------------------
# Pipeline audit
# -----------------------------------------------------------------------------

with audit_tab:
    render_audit()


# =============================================================================
# Footer
# =============================================================================

st.divider()
footer_left, footer_right = st.columns([2, 1])
with footer_left:
    st.markdown(
        '<div class="footnote">FinTel · Financial News &amp; Market Intelligence · '
        'Gold V4 PostgreSQL dashboard</div>',
        unsafe_allow_html=True,
    )
with footer_right:
    st.markdown(
        f'<div class="footnote" style="text-align:right">Displayed timezone: IST · '
        f'Generated {escape(datetime.now(IST).strftime("%d %b %Y, %H:%M:%S"))}</div>',
        unsafe_allow_html=True,
    )
