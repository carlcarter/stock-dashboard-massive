import { LightningElement, track, wire, api } from 'lwc';
import { getRecord, getFieldValue }           from 'lightning/uiRecordApi';
import TICKER_FIELD                           from '@salesforce/schema/Account.Ticker__c';
import getDashboardData from '@salesforce/apex/MassiveApiController.getDashboardData';
import getMoreNews      from '@salesforce/apex/MassiveApiController.getMoreNews';

const DEFAULT_TICKER    = 'AAPL';
const DEFAULT_LIMIT     = '10';
const TICKER_REGEX      = /^[A-Z]{1,5}(\.[A-Z]{1,2})?$/;

const LIMIT_OPTIONS = [
    { label: '5 articles',  value: '5'  },
    { label: '10 articles', value: '10' },
    { label: '25 articles', value: '25' },
    { label: '50 articles', value: '50' },
];

export default class MassiveStockResearchDashboard extends LightningElement {

    // ─── State ────────────────────────────────────────────────────────────────

    // When placed on a Record Page, recordId is set automatically by the platform.
    // When placed on a Home/App Page it will be undefined — the component falls
    // back to DEFAULT_TICKER or whatever the user types in the override field.
    @api  recordId;

    // The value the user has typed into the override input (starts empty).
    // When populated it takes priority over the record field value.
    @track overrideTicker = '';

    @track overviewDate  = '';
    @track newsLimit     = DEFAULT_LIMIT;
    @track company       = null;
    @track news          = [];
    @track nextNewsUrl   = null;
    @track rsi           = null;
    @track rsiError      = null;
    @track sma           = null;
    @track smaError      = null;
    @track isLoading     = false;
    @track isLoadingMore = false;
    @track errorMessage  = null;
    @track overviewError = null;
    @track newsError     = null;

    // Tracks whether the wire has returned at least once, so we don't fire
    // loadDashboard() in connectedCallback AND again on the first wire result.
    _wireResolved = false;

    limitOptions = LIMIT_OPTIONS;

    // ─── Record wire ──────────────────────────────────────────────────────────

    @wire(getRecord, { recordId: '$recordId', fields: [TICKER_FIELD] })
    wiredAccount({ data, error }) {
        if (data) {
            const recordTicker = getFieldValue(data, TICKER_FIELD);
            // If the user hasn't typed an override yet, seed the displayed ticker
            // from the record field so the input shows the current value.
            if (!this.overrideTicker && recordTicker) {
                this.overrideTicker = recordTicker;
            }
        }
        // Load once the wire settles (even on error — fall back to default/override).
        if (!this._wireResolved) {
            this._wireResolved = true;
            this.loadDashboard();
        }
    }

    // ─── Effective ticker (what actually gets searched) ───────────────────────

    get effectiveTicker() {
        const t = (this.overrideTicker || '').trim().toUpperCase();
        return t || DEFAULT_TICKER;
    }

    // ─── Lifecycle ────────────────────────────────────────────────────────────

    connectedCallback() {
        // If there's no recordId the wire will never fire, so load immediately.
        if (!this.recordId) {
            this.loadDashboard();
        }
        // If recordId is present, loadDashboard() is called by wiredAccount
        // once the wire resolves, so we don't duplicate the call here.
    }

    // ─── Event handlers ───────────────────────────────────────────────────────

    handleTickerChange(event) {
        this.overrideTicker = event.detail.value.toUpperCase();
    }

    handleDateChange(event) {
        this.overviewDate = event.detail.value;
    }

    handleLimitChange(event) {
        this.newsLimit = event.detail.value;
    }

    handleSearch() {
        if (!this.isTickerValid) {
            this.errorMessage = 'Please enter a valid ticker symbol (e.g. AAPL, BRK.A).';
            return;
        }
        this.errorMessage = null;
        this.loadDashboard();
    }

    handleRefresh() {
        this.loadDashboard();
    }

    handleKeyDown(event) {
        if (event.key === 'Enter') this.handleSearch();
    }

    handleLoadMore() {
        if (!this.nextNewsUrl || this.isLoadingMore) return;
        this.isLoadingMore = true;
        getMoreNews({ nextUrl: this.nextNewsUrl })
            .then(result => {
                const newArticles = this.enrichArticles(result.articles || []);
                this.news         = [...this.news, ...newArticles];
                this.nextNewsUrl  = result.nextUrl || null;
            })
            .catch(err => {
                this.newsError = this.extractError(err);
            })
            .finally(() => {
                this.isLoadingMore = false;
            });
    }

    handleImageError(event) {
        event.target.style.display = 'none';
    }

    // ─── Data loading ─────────────────────────────────────────────────────────

    loadDashboard() {
        this.isLoading    = true;
        this.errorMessage = null;
        this.overviewError = null;
        this.newsError    = null;
        this.rsiError     = null;
        this.smaError     = null;
        this.company      = null;
        this.news         = [];
        this.nextNewsUrl  = null;
        this.rsi          = null;
        this.sma          = null;

        getDashboardData({
            ticker:       this.effectiveTicker,
            overviewDate: this.overviewDate || null,
            newsLimit:    parseInt(this.newsLimit, 10),
        })
            .then(result => {
                if (result.overview) {
                    this.company = this.enrichCompany(result.overview);
                }
                if (result.overviewError) {
                    this.overviewError = result.overviewError;
                }
                if (result.news) {
                    this.news = this.enrichArticles(result.news);
                }
                if (result.newsError) {
                    this.newsError = result.newsError;
                }
                this.nextNewsUrl = result.nextNewsUrl || null;
                if (result.rsi && result.rsi.length > 0) {
                    // API returns desc; reverse to ascending for left-to-right chart rendering
                    this.rsi = [...result.rsi].reverse();
                }
                if (result.rsiError) {
                    this.rsiError = result.rsiError;
                }
                if (result.sma && result.sma.length > 0) {
                    // API returns desc; reverse to ascending for left-to-right chart rendering
                    this.sma = [...result.sma].reverse();
                }
                if (result.smaError) {
                    this.smaError = result.smaError;
                }
            })
            .catch(err => {
                this.errorMessage = this.extractError(err);
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    // ─── Data enrichment (computed display properties attached to data) ────────

    enrichCompany(overview) {
        return {
            ...overview,
            formattedMarketCap:    this.formatCompactCurrency(overview.marketCap, overview.currencyName),
            formattedEmployees:    this.formatNumber(overview.totalEmployees),
            formattedWeightedShares: this.formatCompactNumber(overview.weightedSharesOutstanding),
            formattedShareClassShares: this.formatCompactNumber(overview.shareClassSharesOutstanding),
            formattedAddress:      this.buildAddress(overview),
            formattedListDate:     this.formatDate(overview.listDate),
            activeLabel:           overview.active ? 'Active' : 'Inactive',
            activeClass:           overview.active ? 'badge badge-success' : 'badge badge-neutral',
            displayLogoUrl:        overview.logoUrl || overview.iconUrl || null,
            currencyDisplay:       (overview.currencyName || '').toUpperCase(),
            marketDisplay:         this.titleCase(overview.market),
            localeDisplay:         (overview.locale || '').toUpperCase(),
        };
    }

    enrichArticles(articles) {
        return (articles || []).map(a => ({
            ...a,
            formattedDate:      this.formatDateTime(a.publishedUtc),
            hasTickers:         a.tickers && a.tickers.length > 0,
            hasKeywords:        a.keywords && a.keywords.length > 0,
            hasInsights:        a.insights && a.insights.length > 0,
            hasImage:           !!a.imageUrl,
            hasPublisherLogo:   !!a.publisherLogoUrl,
            hasAmpUrl:          !!a.ampUrl,
            tickerItems:        (a.tickers  || []).map(t => ({ key: t, label: t })),
            keywordItems:       (a.keywords || []).map((k, i) => ({ key: k + i, label: k })),
            insightItems:       (a.insights || []).map((ins, i) => ({
                ...ins,
                key:              ins.ticker + i,
                sentimentClass:   this.sentimentClass(ins.sentiment),
                sentimentLabel:   this.titleCase(ins.sentiment),
            })),
        }));
    }

    // ─── Computed getters ─────────────────────────────────────────────────────

    get hasCompany() {
        return !!this.company;
    }

    get hasNews() {
        return this.news && this.news.length > 0;
    }

    get hasNextPage() {
        return !!this.nextNewsUrl;
    }

    get isTickerValid() {
        return TICKER_REGEX.test(this.effectiveTicker);
    }

    // Convenience getter for the HTML — used in spinner label and empty-state copy.
    get activeTicker() {
        return this.effectiveTicker;
    }

    get searchButtonDisabled() {
        return this.isLoading || !this.isTickerValid;
    }

    get sentimentSummary() {
        const summary = { positive: 0, negative: 0, neutral: 0, total: 0 };
        this.news.forEach(article => {
            (article.insights || []).forEach(ins => {
                summary.total++;
                const s = (ins.sentiment || '').toLowerCase();
                if (s === 'positive') summary.positive++;
                else if (s === 'negative') summary.negative++;
                else summary.neutral++;
            });
        });
        const total = summary.total || 1;
        return {
            ...summary,
            hasSentiment:   summary.total > 0,
            positiveWidth:  `width:${Math.round((summary.positive / total) * 100)}%`,
            negativeWidth:  `width:${Math.round((summary.negative / total) * 100)}%`,
            neutralWidth:   `width:${Math.round((summary.neutral  / total) * 100)}%`,
            positiveLabel:  `${Math.round((summary.positive / total) * 100)}%`,
            negativeLabel:  `${Math.round((summary.negative / total) * 100)}%`,
            neutralLabel:   `${Math.round((summary.neutral  / total) * 100)}%`,
        };
    }

    get hasOverviewError()  { return !!this.overviewError; }
    get hasNewsError()      { return !!this.newsError; }
    get hasErrorMessage()   { return !!this.errorMessage; }
    get hasRsiError()       { return !!this.rsiError; }
    get hasRsi()            { return this.rsi && this.rsi.length > 0; }
    get hasSmaError()       { return !!this.smaError; }
    get hasSma()            { return this.sma && this.sma.length > 0; }

    get currentYear() {
        return new Date().getFullYear();
    }

    get articleCount() {
        return this.news ? this.news.length : 0;
    }

    // ─── RSI chart ────────────────────────────────────────────────────────────

    get rsiChart() {
        if (!this.hasRsi) return null;
        const points  = this.rsi;
        const W = 800, H = 200;
        const PAD = { top: 12, right: 16, bottom: 28, left: 36 };
        const chartW = W - PAD.left - PAD.right;
        const chartH = H - PAD.top  - PAD.bottom;

        // RSI is always 0–100
        const minVal = 0, maxVal = 100;
        const n = points.length;

        const xOf = i  => PAD.left + (i / (n - 1)) * chartW;
        const yOf = v  => PAD.top  + chartH - ((v - minVal) / (maxVal - minVal)) * chartH;

        // Main line path
        const linePath = points.map((p, i) =>
            `${i === 0 ? 'M' : 'L'}${xOf(i).toFixed(1)},${yOf(p.value).toFixed(1)}`
        ).join(' ');

        // Filled area under the line, back along the bottom
        const areaPath = linePath
            + ` L${xOf(n - 1).toFixed(1)},${(PAD.top + chartH).toFixed(1)}`
            + ` L${xOf(0).toFixed(1)},${(PAD.top + chartH).toFixed(1)} Z`;

        // Zone reference lines (y coordinates)
        const y70 = yOf(70).toFixed(1);
        const y30 = yOf(30).toFixed(1);
        const y50 = yOf(50).toFixed(1);

        // Overbought fill: rect from top of chart to y=70 line
        const obTop    = PAD.top.toFixed(1);
        const obHeight = (yOf(70) - PAD.top).toFixed(1);

        // Oversold fill: rect from y=30 line to bottom of chart
        const osTop    = yOf(30).toFixed(1);
        const osHeight = (PAD.top + chartH - yOf(30)).toFixed(1);

        // Latest value badge
        const latest     = points[n - 1];
        const latestVal  = latest.value.toFixed(1);
        const latestZone = latest.value >= 70 ? 'overbought'
                         : latest.value <= 30 ? 'oversold'
                         : 'neutral';
        const latestZoneLabel = latest.value >= 70 ? 'Overbought'
                              : latest.value <= 30 ? 'Oversold'
                              : 'Neutral';
        const latestZoneClass = `rsi-zone-badge rsi-zone-${latestZone}`;

        // X-axis date labels — show ~5 evenly spaced
        const labelCount = Math.min(5, n);
        const labelStep  = Math.floor((n - 1) / (labelCount - 1));
        const xLabels = Array.from({ length: labelCount }, (_, i) => {
            const idx = Math.min(i * labelStep, n - 1);
            return {
                x:    xOf(idx).toFixed(1),
                y:    (PAD.top + chartH + 18).toFixed(1),
                text: this.formatDateShort(points[idx].timestamp),
            };
        });

        // Y-axis labels
        const yLabels = [
            { y: yOf(100).toFixed(1), text: '100' },
            { y: yOf(70).toFixed(1),  text: '70'  },
            { y: yOf(50).toFixed(1),  text: '50'  },
            { y: yOf(30).toFixed(1),  text: '30'  },
            { y: yOf(0).toFixed(1),   text: '0'   },
        ];

        const chartLeft   = PAD.left.toFixed(1);
        const chartRight  = (PAD.left + chartW).toFixed(1);
        const chartBottom = (PAD.top + chartH).toFixed(1);

        return {
            viewBox:        `0 0 ${W} ${H}`,
            linePath,
            areaPath,
            y70, y30, y50,
            obTop, obHeight,
            osTop, osHeight,
            chartLeft, chartRight, chartBottom,
            xLabels,
            yLabels,
            latestVal,
            latestZone,
            latestZoneLabel,
            latestZoneClass,
            latestDate: this.formatDateShort(latest.timestamp),
        };
    }

    get smaChart() {
        if (!this.hasSma) return null;
        const points = this.sma;
        const W = 800, H = 200;
        const PAD = { top: 12, right: 16, bottom: 28, left: 56 };
        const chartW = W - PAD.left - PAD.right;
        const chartH = H - PAD.top  - PAD.bottom;

        const vals   = points.map(p => p.value);
        const minVal = Math.min(...vals);
        const maxVal = Math.max(...vals);
        const range  = maxVal - minVal || 1;
        const n      = points.length;

        const xOf = i => PAD.left + (i / (n - 1)) * chartW;
        const yOf = v => PAD.top  + chartH - ((v - minVal) / range) * chartH;

        const linePath = points.map((p, i) =>
            `${i === 0 ? 'M' : 'L'}${xOf(i).toFixed(1)},${yOf(p.value).toFixed(1)}`
        ).join(' ');

        const areaPath = linePath
            + ` L${xOf(n - 1).toFixed(1)},${(PAD.top + chartH).toFixed(1)}`
            + ` L${xOf(0).toFixed(1)},${(PAD.top + chartH).toFixed(1)} Z`;

        const chartLeft   = PAD.left.toFixed(1);
        const chartRight  = (PAD.left + chartW).toFixed(1);
        const chartBottom = (PAD.top + chartH).toFixed(1);

        // Horizontal guide lines at min, mid, max
        const midVal  = (minVal + maxVal) / 2;
        const yGuides = [
            { y: yOf(maxVal).toFixed(1), label: this.formatCompactCurrency(maxVal, this.company ? this.company.currencyName : 'usd') },
            { y: yOf(midVal).toFixed(1), label: this.formatCompactCurrency(midVal, this.company ? this.company.currencyName : 'usd') },
            { y: yOf(minVal).toFixed(1), label: this.formatCompactCurrency(minVal, this.company ? this.company.currencyName : 'usd') },
        ];

        // X-axis date labels — ~5 evenly spaced
        const labelCount = Math.min(5, n);
        const labelStep  = Math.floor((n - 1) / (labelCount - 1));
        const xLabels = Array.from({ length: labelCount }, (_, i) => {
            const idx = Math.min(i * labelStep, n - 1);
            return {
                x:    xOf(idx).toFixed(1),
                y:    (PAD.top + chartH + 18).toFixed(1),
                text: this.formatDateShort(points[idx].timestamp),
            };
        });

        // Latest and % change
        const latest      = points[n - 1];
        const first       = points[0];
        const pctChange   = ((latest.value - first.value) / first.value) * 100;
        const isUp        = pctChange >= 0;
        const trendClass  = isUp ? 'sma-trend-up' : 'sma-trend-down';
        const trendSign   = isUp ? '+' : '';
        const trendLabel  = `${trendSign}${pctChange.toFixed(1)}% over period`;

        return {
            viewBox:       `0 0 ${W} ${H}`,
            linePath,
            areaPath,
            chartLeft, chartRight, chartBottom,
            yGuides,
            xLabels,
            latestVal:   this.formatCompactCurrency(latest.value, this.company ? this.company.currencyName : 'usd'),
            latestDate:  this.formatDateShort(latest.timestamp),
            firstDate:   this.formatDateShort(first.timestamp),
            trendClass,
            trendLabel,
            pointCount:  n,
        };
    }

    // ─── Formatters ───────────────────────────────────────────────────────────

    formatCompactCurrency(value, currencyCode) {
        if (value == null) return '—';
        const code = (currencyCode || 'USD').toUpperCase();
        const abs  = Math.abs(value);
        let formatted;
        if (abs >= 1e12)      formatted = (value / 1e12).toFixed(2) + 'T';
        else if (abs >= 1e9)  formatted = (value / 1e9).toFixed(2) + 'B';
        else if (abs >= 1e6)  formatted = (value / 1e6).toFixed(2) + 'M';
        else                  formatted = this.formatNumber(value);
        try {
            const symbol = new Intl.NumberFormat('en-US', { style: 'currency', currency: code, maximumFractionDigits: 0 })
                .formatToParts(0)
                .find(p => p.type === 'currency')?.value || '$';
            return symbol + formatted;
        } catch {
            return '$' + formatted;
        }
    }

    formatCompactNumber(value) {
        if (value == null) return '—';
        const abs = Math.abs(value);
        if (abs >= 1e12)      return (value / 1e12).toFixed(2) + 'T';
        if (abs >= 1e9)       return (value / 1e9).toFixed(2) + 'B';
        if (abs >= 1e6)       return (value / 1e6).toFixed(2) + 'M';
        if (abs >= 1e3)       return (value / 1e3).toFixed(1) + 'K';
        return String(value);
    }

    formatNumber(value) {
        if (value == null) return '—';
        return new Intl.NumberFormat('en-US').format(value);
    }

    formatDate(dateStr) {
        if (!dateStr) return '—';
        try {
            return new Intl.DateTimeFormat('en-GB', { year: 'numeric', month: 'short', day: 'numeric' })
                .format(new Date(dateStr));
        } catch { return dateStr; }
    }

    formatDateTime(utcStr) {
        if (!utcStr) return '—';
        try {
            return new Intl.DateTimeFormat('en-GB', {
                year: 'numeric', month: 'short', day: 'numeric',
                hour: '2-digit', minute: '2-digit', timeZoneName: 'short'
            }).format(new Date(utcStr));
        } catch { return utcStr; }
    }

    buildAddress(overview) {
        const parts = [
            overview.address1,
            overview.address2,
            overview.city,
            overview.state,
            overview.postalCode,
        ].filter(Boolean);
        return parts.length ? parts.join(', ') : null;
    }

    formatDateShort(epochMs) {
        if (!epochMs) return '';
        try {
            return new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'short', year: '2-digit' })
                .format(new Date(epochMs));
        } catch { return ''; }
    }

    titleCase(str) {
        if (!str) return '';
        return str.charAt(0).toUpperCase() + str.slice(1).toLowerCase();
    }

    sentimentClass(sentiment) {
        const s = (sentiment || '').toLowerCase();
        if (s === 'positive') return 'sentiment-badge sentiment-positive';
        if (s === 'negative') return 'sentiment-badge sentiment-negative';
        return 'sentiment-badge sentiment-neutral';
    }

    extractError(err) {
        if (err && err.body && err.body.message) return err.body.message;
        if (err && err.message) return err.message;
        return 'An unexpected error occurred. Please try again.';
    }
}
