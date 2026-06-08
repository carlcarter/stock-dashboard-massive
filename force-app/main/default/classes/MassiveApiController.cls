/**
 * MassiveApiController
 *
 * Server-side proxy for the Massive.com REST API.
 * The API key never leaves the server — LWC only receives parsed data.
 *
 * SETUP AFTER DEPLOYMENT:
 * 1. Go to Setup > Custom Metadata Types > Massive API Config > Manage Records
 * 2. Open the "Default" record
 * 3. Paste your Massive.com API key into the "API Key" field
 * 4. Save
 *
 * Alternatively, edit force-app/main/default/customMetadata/Massive_API_Config.Default.md-meta.xml
 * and redeploy.
 */
public with sharing class MassiveApiController {

    // ─── Config ──────────────────────────────────────────────────────────────

    private static final String CONFIG_DEVELOPER_NAME = 'Default';
    private static final Pattern TICKER_PATTERN = Pattern.compile('^[A-Z]{1,5}(\\.[A-Z]{1,2})?$');

    @TestVisible private static String cachedBaseUrl;
    @TestVisible private static String cachedApiKey;

    private static void loadConfig() {
        if (cachedApiKey != null) return;
        List<Massive_API_Config__mdt> configs = [
            SELECT Base_URL__c, API_Key__c
            FROM Massive_API_Config__mdt
            WHERE DeveloperName = :CONFIG_DEVELOPER_NAME
            LIMIT 1
        ];
        if (configs.isEmpty()) {
            throw new MassiveApiException('Massive API Config custom metadata record "Default" not found. See setup instructions in MassiveApiController.cls.');
        }
        cachedBaseUrl = configs[0].Base_URL__c.removeEnd('/');
        cachedApiKey  = configs[0].API_Key__c;
        if (String.isBlank(cachedApiKey) || cachedApiKey == 'PASTE_API_KEY_HERE') {
            throw new MassiveApiException('Massive API key is not configured. Open Setup > Custom Metadata Types > Massive API Config > Default and paste your real API key.');
        }
    }

    // ─── Public AuraEnabled methods ───────────────────────────────────────────

    /**
     * Fetches both ticker overview and news in a single round-trip.
     * This is the primary method called by the LWC on initial load and refresh.
     */
    @AuraEnabled(cacheable=false)
    public static DashboardResponse getDashboardData(String ticker, String overviewDate, Integer newsLimit) {
        ticker = validateTicker(ticker);
        loadConfig();
        DashboardResponse resp = new DashboardResponse();
        try {
            resp.overview = fetchTickerOverview(ticker, overviewDate);
        } catch (MassiveApiException e) {
            resp.overviewError = e.getMessage();
        }
        try {
            NewsResponse nr = fetchNews(ticker, newsLimit != null ? newsLimit : 10);
            resp.news         = nr.articles;
            resp.nextNewsUrl  = nr.nextUrl;
            resp.newsCount    = nr.count;
        } catch (MassiveApiException e) {
            resp.newsError = e.getMessage();
        }
        try {
            resp.rsi = fetchRsi(ticker);
        } catch (MassiveApiException e) {
            resp.rsiError = e.getMessage();
        }
        try {
            resp.sma = fetchSma(ticker);
        } catch (MassiveApiException e) {
            resp.smaError = e.getMessage();
        }
        return resp;
    }

    /**
     * Fetches daily RSI-14 for a ticker. Returns up to 100 most-recent data
     * points, descending (reversed to ascending in the LWC).
     */
    @AuraEnabled(cacheable=false)
    public static List<IndicatorDataPoint> getRsi(String ticker) {
        ticker = validateTicker(ticker);
        loadConfig();
        return fetchRsi(ticker);
    }

    /**
     * Fetches daily SMA-10 (close price proxy) for a ticker.
     * Returns up to 365 data points in ascending order.
     */
    @AuraEnabled(cacheable=false)
    public static List<IndicatorDataPoint> getSma(String ticker) {
        ticker = validateTicker(ticker);
        loadConfig();
        return fetchSma(ticker);
    }

    /**
     * Fetches ticker overview only.
     * overviewDate is optional (YYYY-MM-DD); pass null or blank for latest.
     */
    @AuraEnabled(cacheable=false)
    public static TickerOverviewResult getTickerOverview(String ticker, String overviewDate) {
        ticker = validateTicker(ticker);
        loadConfig();
        return fetchTickerOverview(ticker, overviewDate);
    }

    /**
     * Fetches news for a ticker.
     */
    @AuraEnabled(cacheable=false)
    public static NewsResponse getNews(String ticker, Integer newsLimit) {
        ticker = validateTicker(ticker);
        loadConfig();
        return fetchNews(ticker, newsLimit != null ? newsLimit : 10);
    }

    /**
     * Loads the next page of news using a cursor URL returned by a previous call.
     * The LWC passes the raw next_url back; Apex validates it is a Massive URL
     * before use — the API key is never sent to or stored by the LWC.
     */
    @AuraEnabled(cacheable=false)
    public static NewsResponse getMoreNews(String nextUrl) {
        loadConfig();
        validateNextUrl(nextUrl);
        // Strip any apiKey param that may already be in the cursor, then re-append ours
        String cleanUrl = stripApiKeyParam(nextUrl);
        String separator = cleanUrl.contains('?') ? '&' : '?';
        String fullUrl = cleanUrl + separator + 'apiKey=' + EncodingUtil.urlEncode(cachedApiKey, 'UTF-8');
        HttpResponse httpResp = makeCallout(fullUrl);
        return parseNewsResponse(httpResp);
    }

    // ─── Private helpers ──────────────────────────────────────────────────────

    private static TickerOverviewResult fetchTickerOverview(String ticker, String overviewDate) {
        String path = '/v3/reference/tickers/' + EncodingUtil.urlEncode(ticker, 'UTF-8');
        String url  = cachedBaseUrl + path + '?apiKey=' + EncodingUtil.urlEncode(cachedApiKey, 'UTF-8');
        if (String.isNotBlank(overviewDate)) {
            url += '&date=' + EncodingUtil.urlEncode(overviewDate.trim(), 'UTF-8');
        }
        HttpResponse httpResp = makeCallout(url);
        return parseTickerOverviewResponse(httpResp);
    }

    private static List<IndicatorDataPoint> fetchRsi(String ticker) {
        String url = cachedBaseUrl
            + '/v1/indicators/rsi/' + EncodingUtil.urlEncode(ticker, 'UTF-8')
            + '?timespan=day&adjusted=true&window=14&series_type=close&order=desc&limit=100'
            + '&apiKey=' + EncodingUtil.urlEncode(cachedApiKey, 'UTF-8');
        HttpResponse httpResp = makeCallout(url);
        return parseIndicatorResponse(httpResp);
    }

    private static List<IndicatorDataPoint> fetchSma(String ticker) {
        String url = cachedBaseUrl
            + '/v1/indicators/sma/' + EncodingUtil.urlEncode(ticker, 'UTF-8')
            + '?timespan=day&adjusted=true&window=10&series_type=close&order=desc&limit=365'
            + '&apiKey=' + EncodingUtil.urlEncode(cachedApiKey, 'UTF-8');
        HttpResponse httpResp = makeCallout(url);
        return parseIndicatorResponse(httpResp);
    }

    @TestVisible
    private static List<IndicatorDataPoint> parseIndicatorResponse(HttpResponse httpResp) {
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(httpResp.getBody());
        String status = (String) root.get('status');
        if (status != 'OK') {
            String msg = root.containsKey('error') ? (String) root.get('error') : 'Indicator API returned status: ' + status;
            throw new MassiveApiException(msg);
        }
        Map<String, Object> results = safeMap(root, 'results');
        if (results == null) throw new MassiveApiException('No results in indicator response.');
        List<Object> rawValues = results.containsKey('values') ? (List<Object>) results.get('values') : new List<Object>();
        List<IndicatorDataPoint> points = new List<IndicatorDataPoint>();
        for (Object rv : rawValues) {
            Map<String, Object> v = (Map<String, Object>) rv;
            IndicatorDataPoint p = new IndicatorDataPoint();
            p.timestamp = lng(v, 'timestamp');
            p.value     = dbl(v, 'value');
            if (p.timestamp != null && p.value != null) points.add(p);
        }
        return points;
    }

    private static NewsResponse fetchNews(String ticker, Integer lim) {
        String url = cachedBaseUrl
            + '/v2/reference/news?ticker=' + EncodingUtil.urlEncode(ticker, 'UTF-8')
            + '&order=desc'
            + '&limit=' + lim
            + '&sort=published_utc'
            + '&apiKey=' + EncodingUtil.urlEncode(cachedApiKey, 'UTF-8');
        HttpResponse httpResp = makeCallout(url);
        return parseNewsResponse(httpResp);
    }

    private static HttpResponse makeCallout(String url) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(url);
        req.setMethod('GET');
        req.setTimeout(30000);
        req.setHeader('Accept', 'application/json');
        Http http = new Http();
        HttpResponse resp = http.send(req);
        if (resp.getStatusCode() < 200 || resp.getStatusCode() >= 300) {
            throw new MassiveApiException('HTTP ' + resp.getStatusCode() + ' from Massive API: ' + resp.getStatus());
        }
        return resp;
    }

    @TestVisible
    private static TickerOverviewResult parseTickerOverviewResponse(HttpResponse httpResp) {
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(httpResp.getBody());
        String status = (String) root.get('status');
        if (status != 'OK') {
            String msg = root.containsKey('error') ? (String) root.get('error') : 'API returned status: ' + status;
            throw new MassiveApiException(msg);
        }
        Map<String, Object> r = (Map<String, Object>) root.get('results');
        if (r == null) {
            throw new MassiveApiException('No results in ticker overview response.');
        }
        TickerOverviewResult res = new TickerOverviewResult();
        res.ticker               = str(r, 'ticker');
        res.name                 = str(r, 'name');
        res.active               = bool(r, 'active');
        res.market               = str(r, 'market');
        res.locale               = str(r, 'locale');
        res.primaryExchange      = str(r, 'primary_exchange');
        res.currencyName         = str(r, 'currency_name');
        res.type                 = str(r, 'type');
        res.cik                  = str(r, 'cik');
        res.compositeFigi        = str(r, 'composite_figi');
        res.shareClassFigi       = str(r, 'share_class_figi');
        res.tickerRoot           = str(r, 'ticker_root');
        res.tickerSuffix         = str(r, 'ticker_suffix');
        res.listDate             = str(r, 'list_date');
        res.homepageUrl          = str(r, 'homepage_url');
        res.phoneNumber          = str(r, 'phone_number');
        res.description          = str(r, 'description');
        res.sicCode              = str(r, 'sic_code');
        res.sicDescription       = str(r, 'sic_description');
        res.roundLot             = lng(r, 'round_lot');
        res.marketCap            = dbl(r, 'market_cap');
        res.totalEmployees       = lng(r, 'total_employees');
        res.weightedSharesOutstanding   = lng(r, 'weighted_shares_outstanding');
        res.shareClassSharesOutstanding = lng(r, 'share_class_shares_outstanding');
        Map<String, Object> addr = safeMap(r, 'address');
        if (addr != null) {
            res.address1   = str(addr, 'address1');
            res.address2   = str(addr, 'address2');
            res.city       = str(addr, 'city');
            res.state      = str(addr, 'state');
            res.postalCode = str(addr, 'postal_code');
        }
        Map<String, Object> branding = safeMap(r, 'branding');
        if (branding != null) {
            res.logoUrl = str(branding, 'logo_url');
            res.iconUrl = str(branding, 'icon_url');
        }
        return res;
    }

    @TestVisible
    private static NewsResponse parseNewsResponse(HttpResponse httpResp) {
        Map<String, Object> root = (Map<String, Object>) JSON.deserializeUntyped(httpResp.getBody());
        String status = (String) root.get('status');
        if (status != 'OK') {
            String msg = root.containsKey('error') ? (String) root.get('error') : 'API returned status: ' + status;
            throw new MassiveApiException(msg);
        }
        NewsResponse nr = new NewsResponse();
        nr.count   = root.containsKey('count') ? Integer.valueOf(String.valueOf(root.get('count'))) : 0;
        nr.nextUrl = (String) root.get('next_url');
        // Strip the apiKey from next_url before returning to client
        if (String.isNotBlank(nr.nextUrl)) {
            nr.nextUrl = stripApiKeyParam(nr.nextUrl);
        }
        List<Object> rawArticles = root.containsKey('results') ? (List<Object>) root.get('results') : new List<Object>();
        nr.articles = new List<NewsArticle>();
        for (Object rawArticle : rawArticles) {
            Map<String, Object> a = (Map<String, Object>) rawArticle;
            NewsArticle article     = new NewsArticle();
            article.id              = str(a, 'id');
            article.title           = str(a, 'title');
            article.author          = str(a, 'author');
            article.publishedUtc    = str(a, 'published_utc');
            article.articleUrl      = str(a, 'article_url');
            article.ampUrl          = str(a, 'amp_url');
            article.imageUrl        = str(a, 'image_url');
            article.description     = str(a, 'description');
            article.tickers         = strList(a, 'tickers');
            article.keywords        = strList(a, 'keywords');
            Map<String, Object> pub = safeMap(a, 'publisher');
            if (pub != null) {
                article.publisherName       = str(pub, 'name');
                article.publisherLogoUrl    = str(pub, 'logo_url');
                article.publisherFaviconUrl = str(pub, 'favicon_url');
                article.publisherHomepage   = str(pub, 'homepage_url');
            }
            List<Object> rawInsights = a.containsKey('insights') ? (List<Object>) a.get('insights') : new List<Object>();
            article.insights = new List<NewsInsight>();
            for (Object rawInsight : rawInsights) {
                Map<String, Object> ins = (Map<String, Object>) rawInsight;
                NewsInsight insight          = new NewsInsight();
                insight.ticker               = str(ins, 'ticker');
                insight.sentiment            = str(ins, 'sentiment');
                insight.sentimentReasoning   = str(ins, 'sentiment_reasoning');
                article.insights.add(insight);
            }
            nr.articles.add(article);
        }
        return nr;
    }

    private static String validateTicker(String ticker) {
        if (String.isBlank(ticker)) throw new MassiveApiException('Ticker is required.');
        String t = ticker.trim().toUpperCase();
        if (!TICKER_PATTERN.matcher(t).matches()) {
            throw new MassiveApiException('Invalid ticker format: ' + ticker);
        }
        return t;
    }

    private static void validateNextUrl(String nextUrl) {
        if (String.isBlank(nextUrl)) throw new MassiveApiException('nextUrl is required.');
        if (!nextUrl.startsWith(cachedBaseUrl)) {
            throw new MassiveApiException('nextUrl must begin with the configured Massive base URL.');
        }
    }

    private static String stripApiKeyParam(String url) {
        // Remove apiKey=... from the URL to avoid leaking it
        return url.replaceAll('([?&])apiKey=[^&]*(&?)', '$1').replaceAll('[?&]$', '').replaceAll('\\?&', '?');
    }

    // ─── JSON helper methods ──────────────────────────────────────────────────

    private static String str(Map<String, Object> m, String key) {
        return m.containsKey(key) && m.get(key) != null ? String.valueOf(m.get(key)) : null;
    }

    private static Boolean bool(Map<String, Object> m, String key) {
        return m.containsKey(key) && m.get(key) != null ? (Boolean) m.get(key) : false;
    }

    private static Long lng(Map<String, Object> m, String key) {
        if (!m.containsKey(key) || m.get(key) == null) return null;
        Object v = m.get(key);
        if (v instanceof Long)    return (Long) v;
        if (v instanceof Decimal) return ((Decimal) v).longValue();
        return Long.valueOf(String.valueOf(v));
    }

    private static Double dbl(Map<String, Object> m, String key) {
        if (!m.containsKey(key) || m.get(key) == null) return null;
        Object v = m.get(key);
        if (v instanceof Double)  return (Double) v;
        if (v instanceof Decimal) return ((Decimal) v).doubleValue();
        if (v instanceof Long)    return Double.valueOf((Long) v);
        if (v instanceof Integer) return Double.valueOf((Integer) v);
        return Double.valueOf(String.valueOf(v));
    }

    private static Map<String, Object> safeMap(Map<String, Object> m, String key) {
        if (!m.containsKey(key) || m.get(key) == null) return null;
        return (Map<String, Object>) m.get(key);
    }

    private static List<String> strList(Map<String, Object> m, String key) {
        if (!m.containsKey(key) || m.get(key) == null) return new List<String>();
        List<Object> raw = (List<Object>) m.get(key);
        List<String> out = new List<String>();
        for (Object o : raw) { out.add(String.valueOf(o)); }
        return out;
    }

    // ─── Wrapper classes ──────────────────────────────────────────────────────

    public class DashboardResponse {
        @AuraEnabled public TickerOverviewResult overview;
        @AuraEnabled public String               overviewError;
        @AuraEnabled public List<NewsArticle>    news;
        @AuraEnabled public String               newsError;
        @AuraEnabled public String               nextNewsUrl;
        @AuraEnabled public Integer              newsCount;
        @AuraEnabled public List<IndicatorDataPoint>   rsi;
        @AuraEnabled public String                     rsiError;
        @AuraEnabled public List<IndicatorDataPoint>   sma;
        @AuraEnabled public String                     smaError;
    }

    public class TickerOverviewResult {
        @AuraEnabled public String  ticker;
        @AuraEnabled public String  name;
        @AuraEnabled public Boolean active;
        @AuraEnabled public String  market;
        @AuraEnabled public String  locale;
        @AuraEnabled public String  primaryExchange;
        @AuraEnabled public String  currencyName;
        @AuraEnabled public String  type;
        @AuraEnabled public String  cik;
        @AuraEnabled public String  compositeFigi;
        @AuraEnabled public String  shareClassFigi;
        @AuraEnabled public String  tickerRoot;
        @AuraEnabled public String  tickerSuffix;
        @AuraEnabled public String  listDate;
        @AuraEnabled public String  homepageUrl;
        @AuraEnabled public String  phoneNumber;
        @AuraEnabled public String  description;
        @AuraEnabled public String  sicCode;
        @AuraEnabled public String  sicDescription;
        @AuraEnabled public Long    roundLot;
        @AuraEnabled public Double  marketCap;
        @AuraEnabled public Long    totalEmployees;
        @AuraEnabled public Long    weightedSharesOutstanding;
        @AuraEnabled public Long    shareClassSharesOutstanding;
        @AuraEnabled public String  address1;
        @AuraEnabled public String  address2;
        @AuraEnabled public String  city;
        @AuraEnabled public String  state;
        @AuraEnabled public String  postalCode;
        @AuraEnabled public String  logoUrl;
        @AuraEnabled public String  iconUrl;
    }

    public class NewsResponse {
        @AuraEnabled public List<NewsArticle> articles;
        @AuraEnabled public String            nextUrl;
        @AuraEnabled public Integer           count;
    }

    public class NewsArticle {
        @AuraEnabled public String            id;
        @AuraEnabled public String            title;
        @AuraEnabled public String            author;
        @AuraEnabled public String            publishedUtc;
        @AuraEnabled public String            articleUrl;
        @AuraEnabled public String            ampUrl;
        @AuraEnabled public String            imageUrl;
        @AuraEnabled public String            description;
        @AuraEnabled public List<String>      tickers;
        @AuraEnabled public List<String>      keywords;
        @AuraEnabled public String            publisherName;
        @AuraEnabled public String            publisherLogoUrl;
        @AuraEnabled public String            publisherFaviconUrl;
        @AuraEnabled public String            publisherHomepage;
        @AuraEnabled public List<NewsInsight> insights;
    }

    public class NewsInsight {
        @AuraEnabled public String ticker;
        @AuraEnabled public String sentiment;
        @AuraEnabled public String sentimentReasoning;
    }

    public class IndicatorDataPoint {
        @AuraEnabled public Long   timestamp;
        @AuraEnabled public Double value;
    }

    public class MassiveApiException extends Exception {}
}
