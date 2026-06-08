@IsTest
private class MassiveApiControllerTest {

    // ─── Mock JSON fixtures ───────────────────────────────────────────────────

    private static final String OVERVIEW_OK_JSON = '{'
        + '"status":"OK",'
        + '"request_id":"abc123",'
        + '"results":{'
        +   '"ticker":"AAPL",'
        +   '"name":"Apple Inc.",'
        +   '"active":true,'
        +   '"market":"stocks",'
        +   '"locale":"us",'
        +   '"primary_exchange":"XNAS",'
        +   '"currency_name":"usd",'
        +   '"type":"CS",'
        +   '"cik":"0000320193",'
        +   '"composite_figi":"BBG000B9XRY4",'
        +   '"share_class_figi":"BBG001S5N8V8",'
        +   '"ticker_root":"AAPL",'
        +   '"list_date":"1980-12-12",'
        +   '"homepage_url":"https://www.apple.com",'
        +   '"phone_number":"(408) 996-1010",'
        +   '"description":"Apple designs consumer electronics.",'
        +   '"sic_code":"3571",'
        +   '"sic_description":"ELECTRONIC COMPUTERS",'
        +   '"round_lot":100,'
        +   '"market_cap":2771126040150.0,'
        +   '"total_employees":154000,'
        +   '"weighted_shares_outstanding":16334371000,'
        +   '"share_class_shares_outstanding":16406400000,'
        +   '"address":{"address1":"One Apple Park Way","city":"Cupertino","state":"CA","postal_code":"95014"},'
        +   '"branding":{"logo_url":"https://cdn.example.com/logo.png","icon_url":"https://cdn.example.com/icon.png"}'
        + '}'
        + '}';

    private static final String NEWS_OK_JSON = '{'
        + '"status":"OK",'
        + '"count":1,'
        + '"next_url":"https://api.massive.com/v2/reference/news?cursor=abc",'
        + '"results":[{'
        +   '"id":"story1",'
        +   '"title":"Apple earnings beat expectations",'
        +   '"author":"Jane Doe",'
        +   '"published_utc":"2024-06-24T18:33:53Z",'
        +   '"article_url":"https://example.com/article",'
        +   '"image_url":"https://example.com/img.jpg",'
        +   '"description":"Apple posted record profits.",'
        +   '"tickers":["AAPL"],'
        +   '"keywords":["earnings","tech"],'
        +   '"publisher":{"name":"TechNews","logo_url":"https://example.com/logo.png","favicon_url":"https://example.com/fav.ico","homepage_url":"https://example.com"},'
        +   '"insights":[{"ticker":"AAPL","sentiment":"positive","sentiment_reasoning":"Beat estimates."}]'
        + '}]'
        + '}';

    private static final String NEWS_EMPTY_JSON = '{"status":"OK","count":0,"results":[]}';

    private static final String API_ERROR_JSON = '{"status":"NOT_FOUND","error":"No data found."}';

    private static final String RSI_OK_JSON = '{'
        + '"status":"OK",'
        + '"request_id":"rsi123",'
        + '"results":{'
        +   '"underlying":{"url":"https://api.massive.com/v2/aggs/ticker/AAPL/range/1/day/0/9999999999999"},'
        +   '"values":['
        +     '{"timestamp":1780632000000,"value":60.72},'
        +     '{"timestamp":1780545600000,"value":66.50},'
        +     '{"timestamp":1780459200000,"value":55.10}'
        +   ']'
        + '}'
        + '}';

    private static final String SMA_OK_JSON = '{'
        + '"status":"OK",'
        + '"request_id":"sma123",'
        + '"results":{'
        +   '"underlying":{"url":"https://api.massive.com/v2/aggs/ticker/AAPL/range/1/day/0/9999999999999"},'
        +   '"values":['
        +     '{"timestamp":1718942400000,"value":208.509},'
        +     '{"timestamp":1719201600000,"value":209.634},'
        +     '{"timestamp":1719288000000,"value":211.229}'
        +   ']'
        + '}'
        + '}';

    // ─── Mock HTTP callout ────────────────────────────────────────────────────

    private class MockHttp implements HttpCalloutMock {
        private Integer statusCode;
        private String  body;
        MockHttp(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body       = body;
        }
        public HttpResponse respond(HttpRequest req) {
            HttpResponse resp = new HttpResponse();
            resp.setStatusCode(this.statusCode);
            resp.setStatus(this.statusCode == 200 ? 'OK' : 'Error');
            resp.setBody(this.body);
            return resp;
        }
    }

    // Inject config so tests don't need a real CMT record
    private static void injectConfig() {
        MassiveApiController.cachedBaseUrl = 'https://api.massive.com';
        MassiveApiController.cachedApiKey  = 'TEST_KEY';
    }

    // ─── Ticker overview tests ────────────────────────────────────────────────

    @IsTest
    static void testGetTickerOverview_success() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, OVERVIEW_OK_JSON));
        Test.startTest();
        MassiveApiController.TickerOverviewResult result =
            MassiveApiController.getTickerOverview('AAPL', null);
        Test.stopTest();

        System.assertEquals('AAPL',              result.ticker,          'ticker');
        System.assertEquals('Apple Inc.',        result.name,            'name');
        System.assertEquals(true,                result.active,          'active');
        System.assertEquals('stocks',            result.market,          'market');
        System.assertEquals('XNAS',              result.primaryExchange, 'exchange');
        System.assertEquals('usd',               result.currencyName,    'currency');
        System.assertEquals('ELECTRONIC COMPUTERS', result.sicDescription, 'sic');
        System.assertEquals(154000,              result.totalEmployees,  'employees');
        System.assertNotEquals(null,             result.marketCap,       'marketCap');
        System.assertEquals('Cupertino',         result.city,            'city');
        System.assertEquals('https://cdn.example.com/logo.png', result.logoUrl, 'logoUrl');
        System.assertEquals('Apple designs consumer electronics.', result.description, 'description');
    }

    @IsTest
    static void testGetTickerOverview_withDate() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, OVERVIEW_OK_JSON));
        Test.startTest();
        MassiveApiController.TickerOverviewResult result =
            MassiveApiController.getTickerOverview('AAPL', '2024-01-01');
        Test.stopTest();
        System.assertEquals('AAPL', result.ticker);
    }

    @IsTest
    static void testGetTickerOverview_apiError() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, API_ERROR_JSON));
        Test.startTest();
        try {
            MassiveApiController.getTickerOverview('AAPL', null);
            System.assert(false, 'Expected exception not thrown');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('No data found.', e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void testGetTickerOverview_httpError() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(500, 'Internal Server Error'));
        Test.startTest();
        try {
            MassiveApiController.getTickerOverview('AAPL', null);
            System.assert(false, 'Expected exception not thrown');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assert(e.getMessage().contains('HTTP 500'), 'Message should contain HTTP 500');
        }
        Test.stopTest();
    }

    // ─── News tests ───────────────────────────────────────────────────────────

    @IsTest
    static void testGetNews_success() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, NEWS_OK_JSON));
        Test.startTest();
        MassiveApiController.NewsResponse result = MassiveApiController.getNews('AAPL', 10);
        Test.stopTest();

        System.assertEquals(1, result.count, 'count');
        System.assertEquals(1, result.articles.size(), 'articles size');
        MassiveApiController.NewsArticle a = result.articles[0];
        System.assertEquals('story1',                         a.id,           'id');
        System.assertEquals('Apple earnings beat expectations', a.title,       'title');
        System.assertEquals('Jane Doe',                       a.author,       'author');
        System.assertEquals('TechNews',                       a.publisherName,'publisher');
        System.assertEquals(1, a.insights.size(), 'insights size');
        System.assertEquals('positive', a.insights[0].sentiment, 'sentiment');
        System.assertEquals('AAPL',     a.insights[0].ticker,    'insight ticker');
        // next_url should have apiKey stripped
        System.assert(!result.nextUrl.contains('apiKey'), 'API key must not appear in nextUrl');
        System.assert(result.nextUrl.contains('cursor=abc'), 'cursor should be preserved');
    }

    @IsTest
    static void testGetNews_emptyResults() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, NEWS_EMPTY_JSON));
        Test.startTest();
        MassiveApiController.NewsResponse result = MassiveApiController.getNews('AAPL', 10);
        Test.stopTest();

        System.assertEquals(0, result.articles.size(), 'no articles');
        System.assertEquals(0, result.count, 'count zero');
        System.assertEquals(null, result.nextUrl, 'no next url');
    }

    @IsTest
    static void testGetNews_apiError() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, API_ERROR_JSON));
        Test.startTest();
        try {
            MassiveApiController.getNews('AAPL', 10);
            System.assert(false, 'Expected exception not thrown');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('No data found.', e.getMessage());
        }
        Test.stopTest();
    }

    // ─── getMoreNews tests ────────────────────────────────────────────────────

    @IsTest
    static void testGetMoreNews_success() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, NEWS_OK_JSON));
        Test.startTest();
        MassiveApiController.NewsResponse result =
            MassiveApiController.getMoreNews('https://api.massive.com/v2/reference/news?cursor=abc');
        Test.stopTest();
        System.assertEquals(1, result.articles.size());
    }

    @IsTest
    static void testGetMoreNews_invalidUrl() {
        injectConfig();
        Test.startTest();
        try {
            MassiveApiController.getMoreNews('https://evil.example.com/steal?data=yes');
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assert(e.getMessage().contains('nextUrl must begin'));
        }
        Test.stopTest();
    }

    // ─── RSI tests ────────────────────────────────────────────────────────────

    @IsTest
    static void testGetRsi_success() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, RSI_OK_JSON));
        Test.startTest();
        List<MassiveApiController.IndicatorDataPoint> result = MassiveApiController.getRsi('AAPL');
        Test.stopTest();

        System.assertEquals(3, result.size(), 'should return 3 data points');
        System.assertEquals(1780632000000L, result[0].timestamp, 'first timestamp');
        System.assertNotEquals(null, result[0].value, 'value present');
    }

    @IsTest
    static void testParseRsi_directParse() {
        HttpResponse mockResp = new HttpResponse();
        mockResp.setStatusCode(200);
        mockResp.setBody(RSI_OK_JSON);
        List<MassiveApiController.IndicatorDataPoint> result =
            MassiveApiController.parseIndicatorResponse(mockResp);
        System.assertEquals(3, result.size());
        System.assert(result[0].value > 60.0 && result[0].value < 61.0, 'first RSI value near 60.72');
    }

    @IsTest
    static void testGetRsi_apiError() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, API_ERROR_JSON));
        Test.startTest();
        try {
            MassiveApiController.getRsi('AAPL');
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('No data found.', e.getMessage());
        }
        Test.stopTest();
    }

    // ─── SMA tests ────────────────────────────────────────────────────────────

    @IsTest
    static void testGetSma_success() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, SMA_OK_JSON));
        Test.startTest();
        List<MassiveApiController.IndicatorDataPoint> result = MassiveApiController.getSma('AAPL');
        Test.stopTest();

        System.assertEquals(3, result.size(), 'should return 3 SMA data points');
        System.assertEquals(1718942400000L, result[0].timestamp, 'first timestamp');
        System.assert(result[0].value > 208.0 && result[0].value < 209.0, 'first SMA value near 208.509');
    }

    @IsTest
    static void testGetSma_apiError() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, API_ERROR_JSON));
        Test.startTest();
        try {
            MassiveApiController.getSma('AAPL');
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('No data found.', e.getMessage());
        }
        Test.stopTest();
    }

    // ─── getDashboardData tests ───────────────────────────────────────────────

    @IsTest
    static void testGetDashboardData_success() {
        injectConfig();
        // Returns overview, then news, then RSI, then SMA
        Test.setMock(HttpCalloutMock.class, new MultiMockHttp(
            new List<String>{ OVERVIEW_OK_JSON, NEWS_OK_JSON, RSI_OK_JSON, SMA_OK_JSON }
        ));
        Test.startTest();
        MassiveApiController.DashboardResponse result =
            MassiveApiController.getDashboardData('AAPL', null, 10);
        Test.stopTest();

        System.assertNotEquals(null, result.overview, 'overview present');
        System.assertEquals('Apple Inc.', result.overview.name, 'name');
        System.assertNotEquals(null, result.news, 'news present');
        System.assertEquals(1, result.news.size(), 'news count');
        System.assertEquals(null, result.overviewError, 'no overview error');
        System.assertEquals(null, result.newsError, 'no news error');
        System.assertNotEquals(null, result.rsi, 'rsi present');
        System.assertEquals(3, result.rsi.size(), 'rsi count');
        System.assertEquals(null, result.rsiError, 'no rsi error');
        System.assertNotEquals(null, result.sma, 'sma present');
        System.assertEquals(3, result.sma.size(), 'sma count');
        System.assertEquals(null, result.smaError, 'no sma error');
    }

    // ─── Validation tests ─────────────────────────────────────────────────────

    @IsTest
    static void testValidation_missingTicker() {
        injectConfig();
        Test.startTest();
        try {
            MassiveApiController.getTickerOverview('', null);
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('Ticker is required.', e.getMessage());
        }
        try {
            MassiveApiController.getTickerOverview(null, null);
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assertEquals('Ticker is required.', e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void testValidation_invalidTicker() {
        injectConfig();
        Test.startTest();
        try {
            MassiveApiController.getTickerOverview('AAPL; DROP TABLE', null);
            System.assert(false, 'Expected exception');
        } catch (MassiveApiController.MassiveApiException e) {
            System.assert(e.getMessage().contains('Invalid ticker format'));
        }
        Test.stopTest();
    }

    @IsTest
    static void testValidation_dotTicker() {
        injectConfig();
        Test.setMock(HttpCalloutMock.class, new MockHttp(200, OVERVIEW_OK_JSON));
        Test.startTest();
        // BRK.A is a valid ticker format
        MassiveApiController.TickerOverviewResult result =
            MassiveApiController.getTickerOverview('BRK.A', null);
        Test.stopTest();
        System.assertNotEquals(null, result);
    }

    // ─── Parse helper tests ───────────────────────────────────────────────────

    @IsTest
    static void testParseOverview_directParse() {
        HttpResponse mockResp = new HttpResponse();
        mockResp.setStatusCode(200);
        mockResp.setBody(OVERVIEW_OK_JSON);
        MassiveApiController.TickerOverviewResult r =
            MassiveApiController.parseTickerOverviewResponse(mockResp);
        System.assertEquals('AAPL', r.ticker);
        System.assertEquals(100,    r.roundLot);
        System.assertEquals('BBG000B9XRY4', r.compositeFigi);
    }

    @IsTest
    static void testParseNews_directParse() {
        HttpResponse mockResp = new HttpResponse();
        mockResp.setStatusCode(200);
        mockResp.setBody(NEWS_OK_JSON);
        MassiveApiController.NewsResponse r =
            MassiveApiController.parseNewsResponse(mockResp);
        System.assertEquals(1, r.articles.size());
        System.assertEquals('Beat estimates.', r.articles[0].insights[0].sentimentReasoning);
    }

    // ─── Multi-response mock (for getDashboardData) ───────────────────────────

    private class MultiMockHttp implements HttpCalloutMock {
        private List<String> responses;
        private Integer      idx = 0;
        MultiMockHttp(List<String> responses) {
            this.responses = responses;
        }
        public HttpResponse respond(HttpRequest req) {
            HttpResponse resp = new HttpResponse();
            resp.setStatusCode(200);
            resp.setStatus('OK');
            resp.setBody(responses[Math.min(idx++, responses.size() - 1)]);
            return resp;
        }
    }
}
