# Market Intelligence Dashboard

A Salesforce Lightning Web Component that retrieves and visualises live stock and company data from the [Massive.com](https://massive.com) REST API directly inside a Salesforce org. It works as a standalone dashboard on any Lightning page, and when placed on an Account record page it automatically reads the ticker symbol from `Account.Ticker__c`.

![Market Intelligence Dashboard summary view](images/example-summary.png)

> [View detailed screenshot](images/example-detailed.png)

---

## What it does

- **Company overview** — name, exchange, market cap, employee count, address, SIC classification, branding
- **Company description** — full business description from the reference data API
- **Reference data grid** — FIGI codes, CIK, share counts, round lot, type
- **RSI chart** — 14-period daily Relative Strength Index, last 100 trading days, with overbought/oversold zone indicators
- **Price chart** — 10-period daily SMA of close price, last 365 trading days
- **News feed** — recent articles with publisher details, sentiment insights, keyword and ticker pills, and Load More pagination
- **Sentiment summary** — aggregate of all news insights across loaded articles, with a visual distribution bar

All API calls are made server-side from Apex. The API key never leaves the server and is never visible in browser network traffic or LWC source.

---

## Getting a Massive.com API key

Massive.com is the data provider. Their API is compatible with Polygon.io.

1. Go to [massive.com](https://massive.com) and click **Get Started** or **Sign Up**
2. Create a free account — no credit card is required for the free tier
3. Once logged in, navigate to your **Dashboard** and find the **API Keys** section
4. Copy your default API key — it will look something like `bzpA811SwyYpCTE_WBpdcpvqvi8bZTRl`

---

## Free tier limits

The **Stocks Basic** plan is free ($0/month) and is all you need to run this component for demo and development purposes.

| | Stocks Basic (Free) | Stocks Starter ($29/mo) | Stocks Developer ($79/mo) | Stocks Advanced ($199/mo) |
|---|---|---|---|---|
| **API calls** | **5 per minute** | Unlimited | Unlimited | Unlimited |
| **Historical data** | 2 years | 5 years | 10 years | 20+ years |
| **Data freshness** | End of day | 15-min delayed | 15-min delayed | **Real-time** |
| Technical Indicators | ✓ | ✓ | ✓ | ✓ |
| Reference Data | ✓ | ✓ | ✓ | ✓ |
| WebSockets | — | ✓ | ✓ | ✓ |
| Trades / Quotes | — | — | ✓ | ✓ |
| Financials & Ratios | — | — | — | ✓ |
| Use | Individual | Individual | Individual | Individual (non-pros only) |

### Important: the 5 calls per minute ceiling

This component makes **4 API calls on every search** (ticker overview, news, RSI, SMA). On the free tier that leaves you just 1 call of headroom per minute. In practice this means:

- A single search works fine
- Searching again immediately may hit the rate limit and return an error
- Wait a few seconds between searches and you will not have a problem for demo use
- If you need to demo rapid successive searches, a Stocks Starter plan removes the limit entirely

---

## Deployment

### Prerequisites

- Salesforce CLI (`sf`) installed and authenticated to your target org
- API version 66.0 or later

### Deploy

```bash
sf project deploy start \
  --source-dir force-app/main/default/classes \
  --source-dir force-app/main/default/lwc \
  --source-dir force-app/main/default/objects \
  --source-dir force-app/main/default/remoteSiteSettings \
  --source-dir force-app/main/default/customMetadata
```

> If you have already configured your API key in the org and do not want to overwrite it, omit `--source-dir force-app/main/default/customMetadata` from the command above.

---

## Configuring your API key

After deployment, you need to paste your real Massive.com API key into the Custom Metadata record. There are two ways to do this.

### Option 1 — via Salesforce Setup (recommended after first deploy)

1. In your Salesforce org, go to **Setup**
2. Search for **Custom Metadata Types** in the Quick Find box
3. Click **Massive API Config**
4. Click **Manage Records**
5. Click **Edit** next to the **Default** record
6. Paste your API key into the **API Key** field
7. Click **Save**

This approach is safe to use after the initial deploy and will not be overwritten unless you explicitly redeploy the `customMetadata` directory.

### Option 2 — edit the source file and redeploy

Edit [force-app/main/default/customMetadata/Massive_API_Config.Default.md-meta.xml](force-app/main/default/customMetadata/Massive_API_Config.Default.md-meta.xml) and replace `PASTE_API_KEY_HERE` with your real key:

```xml
<values>
    <field>API_Key__c</field>
    <value xsi:type="xsd:string">YOUR_REAL_KEY_HERE</value>
</values>
```

Then redeploy:

```bash
sf project deploy start --source-dir force-app/main/default/customMetadata
```

> **Important:** Do not commit your real API key to source control. Add the customMetadata directory to `.gitignore` or manage the key via the Setup UI only.

---

## Assigning the permission set

A permission set called **Market Intelligence Dashboard** is included in this project. Assign it to any user who needs to use the component.

It grants:
- Access to the `MassiveApiController` Apex class — required for the component to make any API calls
- Read access to `Account.Ticker__c` — required when the component is placed on an Account record page

To assign it:

1. Go to **Setup → Users → Users**
2. Click the user's name
3. Scroll to **Permission Set Assignments** and click **Edit Assignments**
4. Move **Market Intelligence Dashboard** to the Enabled list and click **Save**

Or via CLI:

```bash
sf org assign permset --name Market_Intelligence_Dashboard --on-behalf-of username@example.com
```

Without this permission set, standard users will see an Apex access error when the component tries to load.

---

## Adding the component to a Lightning page

1. Navigate to any App Page, Home Page, or Account Record Page in your org
2. Click the **Setup** cog → **Edit Page**
3. In the Lightning App Builder, find **massiveStockResearchDashboard** in the component panel (search for "Market Intelligence" or "Massive")
4. Drag it onto the page canvas
5. Click **Save** and **Activate** if prompted

The component works on:

| Page type | Behaviour |
|---|---|
| Lightning App Page | Loads AAPL by default; use the Ticker Override input to search any ticker |
| Lightning Home Page | Same as above |
| Account Record Page | Reads `Account.Ticker__c` automatically and seeds the input; override with any ticker using the input field |

---

## Changing the default ticker

The default ticker (`AAPL`) is set in the LWC JavaScript. To change it, edit line 7 of [force-app/main/default/lwc/massiveStockResearchDashboard/massiveStockResearchDashboard.js](force-app/main/default/lwc/massiveStockResearchDashboard/massiveStockResearchDashboard.js):

```js
const DEFAULT_TICKER = 'AAPL';
```

Change `AAPL` to any valid ticker and redeploy the LWC.

---

## Account field — Ticker__c

The component reads `Account.Ticker__c` when placed on a record page. This is a standard Text(10) field deployed as part of this project.

To populate it on an Account record, add the field to the relevant Account page layout via **Setup → Object Manager → Account → Page Layouts**, then edit any Account record and enter the ticker symbol (e.g. `AAPL`, `MSFT`, `BRK.A`).

---

## Project structure

```
force-app/main/default/
├── classes/
│   ├── MassiveApiController.cls          # Apex proxy — all API calls
│   ├── MassiveApiController.cls-meta.xml
│   ├── MassiveApiControllerTest.cls      # Test class (HttpCalloutMock)
│   └── MassiveApiControllerTest.cls-meta.xml
├── customMetadata/
│   └── Massive_API_Config.Default.md-meta.xml  # ← paste API key here
├── lwc/
│   └── massiveStockResearchDashboard/
│       ├── massiveStockResearchDashboard.html
│       ├── massiveStockResearchDashboard.js
│       ├── massiveStockResearchDashboard.css
│       └── massiveStockResearchDashboard.js-meta.xml
├── permissionsets/
│   └── Market_Intelligence_Dashboard.permissionset-meta.xml
├── objects/
│   ├── Account/fields/Ticker__c.field-meta.xml
│   └── Massive_API_Config__mdt/          # Custom Metadata Type definition
├── remoteSiteSettings/
│   └── Massive_API.remoteSite-meta.xml   # Allows callouts to api.massive.com
```

---

## API endpoints used

| Endpoint | Path | Notes |
|---|---|---|
| Ticker Overview | `GET /v3/reference/tickers/{ticker}` | Company reference data |
| Stock News | `GET /v2/reference/news` | Recent articles with sentiment insights |
| RSI | `GET /v1/indicators/rsi/{ticker}` | 14-period daily, last 100 points |
| SMA | `GET /v1/indicators/sma/{ticker}` | 10-period daily close, last 365 points |

Full API documentation: [massive.com/docs/rest](https://massive.com/docs/rest)

---

## Security notes

- The API key is stored in Custom Metadata and read server-side in Apex only
- It is never serialised into LWC JavaScript, HTML, or any Aura response payload
- The `getMoreNews` Apex method validates that any cursor URL passed from the LWC starts with the configured base URL — arbitrary external URLs are rejected
- Ticker input is validated in Apex against the regex `^[A-Z]{1,5}(\.[A-Z]{1,2})?$` before use in any URL construction
- All Apex is declared `with sharing`
