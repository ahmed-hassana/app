<div align="center">

# 💎 Talvo — Medical Supplies ERP

### Complete Enterprise Resource Planning System for Medical Supply Distribution

**Desktop Application (Python/PyQt5) · Mobile Console (Flutter) · Cloud Infrastructure**

![Version](https://img.shields.io/badge/version-1.1.0-blue)
![Python](https://img.shields.io/badge/Python-3.10+-green)
![Flutter](https://img.shields.io/badge/Flutter-3.24+-cyan)
![License](https://img.shields.io/badge/license-Commercial-orange)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20Android%20%7C%20iOS%20%7C%20Web-lightgrey)

</div>

---

## 🎯 What is Talvo?

**Talvo** is a comprehensive, multi-tenant ERP system purpose-built for **medical supply distribution companies** in Egypt and the MENA region. It manages the complete business lifecycle — from procurement and inventory to sales, collections, treasury, and payroll — with real-time synchronization between a central master server and unlimited branch locations.

> **One system. Every department. Real-time visibility.**

---

## 🏗️ System Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    ☁️  Cloud Layer                       │
│         talvo-api.vercel.app (Branch Registry)          │
│         License Validation · Branch Heartbeats          │
└────────────────────────┬────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────┐
│              🖥️  Master Server (Desktop)                │
│    Python · Flask · SQLAlchemy · SQLite (per tenant)    │
│    Cloudflare Tunnel (auto-healing) · JWT Auth          │
│    Read-Only SQL Tunnel · Offline Queue                 │
└────────────────────────┬────────────────────────────────┘
                         │
            ┌────────────┼────────────┐
            ▼            ▼            ▼
     ┌──────────┐  ┌──────────┐  ┌──────────┐
     │ 🏪 Branch │  │ 🏪 Branch │  │ 📱 Mobile │
     │ Desktop  │  │ Desktop  │  │ Console  │
     │ (PyQt5)  │  │ (PyQt5)  │  │ (Flutter)│
     └──────────┘  └──────────┘  └──────────┘
```

| Layer | Technology | Purpose |
|-------|-----------|---------|
| **Cloud API** | Vercel (Node.js) | Branch registration, license validation, heartbeat tracking |
| **Master Server** | Python · Flask · SQLAlchemy | Central database, REST API, SQL tunnel, JWT auth |
| **Desktop App** | Python · PyQt5 | Full ERP operations (sales, purchases, inventory, HR) |
| **Mobile App** | Flutter (Dart) | Read-only management console, reports, alerts |
| **Connectivity** | Cloudflare Tunnel | Encrypted, zero-config remote access |
| **Distribution** | Nuitka + Inno Setup | Single-file Windows installer |

---

## ✨ Key Features

### 💰 Sales & Invoicing
- Full sales invoice lifecycle (create → approve → pay → close)
- **Dynamic profit tier pricing** — selling prices auto-calculated from purchase cost + tier margin
- Customer-specific discount policies and bonus points system
- Credit sale tracking with configurable payment terms
- **Overdue invoice detection** with automatic late-fee tiers (customizable per dealing type)
- Sales returns with batch-level traceability
- Invoice merging and splitting
- Real-time profit calculation per invoice, per item, per customer

### 🛒 Purchases & Procurement
- Purchase orders with multi-supplier price comparison
- **Partial receiving** — receive items in multiple batches against one PO
- Automatic batch creation on receiving with expiry tracking
- Purchase returns linked to original invoices
- Shortage notebook ("كشكول النواقص") for tracking out-of-stock demand
- Supplier performance history and price analytics

### 📦 Inventory & Batch Management
- **Expiry-aware inventory** — every unit tracked by production batch
- Color-coded expiry alerts (expired / ≤30 days / ≤60 days / safe)
- Multi-warehouse support with transfer tracking
- Automatic low-stock and out-of-stock detection
- Inventory adjustment (stocktaking) with full audit trail
- Real-time stock valuation at cost and at selling price
- Product categories, storage locations, barcode support

### 🏦 Treasury & Cash Flow
- **Unified transaction ledger** (one table for all financial movements)
- Daily and monthly cash journals (الجارد اليومي والشهري)
- Opening/closing balance calculation
- Incoming vs outgoing breakdown by party type
- Payment allocation (FIFO) — customer payments auto-distributed across oldest invoices
- Expense tracking with categories
- Full CSV/Excel export for external accounting

### 👥 Customers & Suppliers
- 360° customer profiles with transaction history
- **Automatic tier classification** based on purchase volume (configurable tiers)
- Credit limit enforcement and breach alerts
- Customer statement printing (Arabic, professional layout)
- Supplier comparison reports across products and prices
- Balance tracking with aging analysis

### 👨‍💼 Employees & Payroll
- Employee records with contracts, departments, supervisors
- **Automatic salary accrual** every 30 days from hire date
- Advances, bonuses, allowances, commissions, grants, deductions
- Salary payment with automatic extras reset
- Payroll reports and CSV export
- Employee activity tracking

### 📊 Reports & Analytics
- Executive dashboard with KPI cards and trend charts
- Sales reports (daily/weekly/monthly/yearly)
- Profit analysis by product, customer, and period
- Collections aging report (current / 1-30 / 31-60 / 61-90 / 90+ days)
- Expiry and stock risk reports
- Supplier price comparison matrix
- Customer profitability ranking
- All reports exportable to CSV/Excel/PDF

### 🔐 Security & Permissions
- Role-based access control (RBAC) with granular permissions
- JWT authentication with 7-day token expiry
- **Read-only SQL tunnel** — remote clients can only execute SELECT queries
- Activity logging for every write operation
- Audit trail with user, timestamp, and change details
- System admin / Tenant admin / Regular user hierarchy

### 🌐 Multi-Branch Architecture
- Master-branch model with unlimited branches per tenant
- **Automatic Cloudflare Tunnel** — self-healing, auto-renewing URLs
- Branch heartbeat monitoring (online/offline detection)
- Real-time data synchronization via SQL tunnel
- Offline operation with automatic queue and retry
- Branch code authentication (`BR-XX-XXXXXXXX`)

### 📱 Mobile Management Console (Flutter)
- **Real-time business monitoring** from any smartphone
- Executive dashboard with treasury, sales, and collections KPIs
- Invoice browsing with payment status and aging
- Collections management with overdue tracking
- Inventory monitoring with expiry alerts
- Employee and payroll overview
- Advanced reports with interactive charts
- CSV export from any screen
- **Demo mode** with realistic seeded data for evaluation
- Works on Android, iOS, and Web (PWA)

---

## 👤 Who Is This For?

| Role | What They Get |
|------|--------------|
| **Business Owner / CEO** | Real-time KPIs, profit visibility, multi-branch oversight from phone |
| **Branch Manager** | Daily operations, sales, inventory, collections |
| **Accountant / CFO** | Treasury journals, aging reports, payment tracking, CSV exports |
| **Sales Team** | Customer profiles, credit limits, pricing, invoice history |
| **Warehouse Manager** | Stock levels, expiry alerts, batch tracking, adjustments |
| **Procurement Officer** | Supplier comparison, purchase orders, receiving |
| **HR Manager** | Employee records, salary accruals, advances, payroll |

---

## 💡 Key Benefits

### ⏱️ Time Savings
- **Automated pricing** — no manual price calculation; tiers compute selling prices instantly
- **FIFO payment allocation** — customer payments auto-distributed, no manual matching
- **Auto salary accrual** — payroll builds itself every 30 days
- **One-click reports** — daily/monthly journals, aging, expiry in seconds

### 💵 Financial Control
- **Real-time treasury balance** — every dirham tracked with running balance
- **Credit limit enforcement** — prevents over-selling on credit
- **Overdue late fees** — automatic, configurable, auditable
- **Profit visibility** — per invoice, per product, per customer

### 📉 Risk Reduction
- **Expiry alerts** — catch expiring batches before they become losses
- **Low stock warnings** — never miss a sale due to stockouts
- **Audit trail** — every change logged with user and timestamp
- **Offline resilience** — operations queue and sync when connection returns

### 🌍 Mobility
- **Check your business from anywhere** — phone, tablet, or browser
- **No VPN needed** — Cloudflare Tunnel handles secure connectivity
- **Read-only safety** — mobile console cannot accidentally modify data

---

## 📋 Key Definitions

| Term | Definition |
|------|-----------|
| **Tenant** | A company/organization using the system. Each tenant has an isolated database |
| **Branch** | A remote location connected to the master via encrypted tunnel |
| **Master Server** | The primary desktop application holding the authoritative database |
| **Profit Tier** | A configurable markup percentage applied to purchase cost to compute selling price |
| **Discount Tier** | Automatic customer classification based on cumulative purchase volume |
| **Batch (التشغيلة)** | A production lot with its own expiry date, cost, and quantity |
| **Treasury (الخزينة)** | The central cash account tracking all monetary inflows and outflows |
| **Aging Bucket** | Classification of receivables by days overdue (0-30, 31-60, 61-90, 90+) |
| **FIFO Allocation** | Payments applied to the oldest unpaid invoices first |
| **Cloudflare Tunnel** | Encrypted connection exposing the local server without opening firewall ports |
| **JWT** | JSON Web Token used for secure API authentication |
| **Read-Only SQL Tunnel** | API endpoint that only allows SELECT queries from remote clients |

---

## 🖥️ Desktop Application

### Screens

| Screen | Capabilities |
|--------|-------------|
| **Dashboard (الجارد)** | Daily/monthly cash journal, KPI cards, treasury balance, alerts |
| **Sales** | Create/view/print invoices, record payments, manage returns |
| **Collections (التحصيلات)** | Overdue tracking, aging buckets, customer statements, payment recording |
| **Purchases** | Purchase orders, receiving, supplier payments, returns |
| **Products** | Product catalog, batch management, pricing tiers, expiry tracking |
| **Inventory** | Stock levels, movements, adjustments, transfers |
| **Customers** | Profiles, balances, statements, tier management |
| **Suppliers** | Profiles, purchase history, price comparison |
| **Employees** | Records, salaries, advances, bonuses, payroll |
| **Companies** | Multi-company management within a tenant |
| **Settings** | Company info, logo, invoice templates, system configuration |
| **Users & Roles** | User management, permission assignment |
| **Branches** | Branch registration, monitoring, network management |
| **Alerts Center** | Expiry, low stock, overdue, credit limit notifications |

### Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| `Ctrl+G` | New Sale Invoice |
| `Ctrl+F` | New Sales Return |
| `Ctrl+D` | New Purchase Invoice |
| `Ctrl+N` | New Purchase Return |
| `Ctrl+Y` | New Product |
| `Ctrl+W` | New Batch |
| `Ctrl+B` | Salaries & Bonuses |
| `Ctrl+M` | Add Financial Transaction |
| `Ctrl+R` | Customer Profit Report |
| `Ctrl+T` | Send Branch Message |
| `Ctrl+1` | Calculator |
| `F5` | Refresh Current Page |

---

## 📱 Mobile Console

### Platforms
- ✅ **Android** — APK (arm64-v8a, armeabi-v7a, x86_64)
- ✅ **iOS** — Via Xcode (requires Apple Developer Account)
- ✅ **Web** — PWA with install support

### Screens

| Screen | Capabilities |
|--------|-------------|
| **Login** | Branch code / license key / direct URL authentication |
| **Dashboard** | Treasury balance, sales KPIs, 30-day trends, top products/customers |
| **Invoices** | Browse, filter, sort, search, bulk select, CSV export |
| **Collections** | Aging buckets, overdue tracking, grouped by customer |
| **Inventory** | Products, batches, expiry monitoring, stock alerts |
| **Parties** | Customers & suppliers with balances and histories |
| **Treasury** | Daily & monthly cash journals with charts |
| **Purchases** | Purchase invoices with receiving status |
| **Employees** | Payroll overview, advances, salary history |
| **Reports** | Interactive charts, period comparison, 12+ live controls |
| **Alerts** | Expiry, stock, overdue, credit limit notifications |
| **Settings** | Connection diagnostics, theme, permissions, local data |

### Security
- **Strictly read-only** — the mobile app cannot write to the master database
- JWT token authentication (7-day expiry)
- All queries validated server-side (only `SELECT` allowed)
- No sensitive data stored unencrypted on device

### Mobile Setup

```bash
cd talvo_mobile

# Install dependencies
flutter pub get

# Generate app icons and splash screen
dart run flutter_launcher_icons
dart run flutter_native_splash:create

# Run in debug mode
flutter run

# Build release APK
flutter build apk --release --split-per-abi
```

### First Login

1. Launch the desktop application
2. Enter your **license key** (32 characters) or **branch code** (`BR-XX-XXXXXXXX`)
3. Login with `user` / `password` (change immediately)
4. For mobile: enter the same branch code → select user → login

---

## 🔧 Building & Distribution

### Desktop (Windows)

```bash
# Build executable with Nuitka
python -m nuitka --mode=onefile --windows-console-mode=disable src/main.py

# Create installer with Inno Setup
# (see build scripts in /scripts/)
```

### Mobile (Android)

```bash
# Split APKs by architecture (smaller downloads)
flutter build apk --release --split-per-abi

# Or single universal APK
flutter build apk --release

# For Google Play
flutter build appbundle --release
```

### Mobile (Web)

```bash
flutter build web --release
```

## 🔑 Authentication Flow

```
User enters Branch Code (BR-XXXXXXXX)
        │
        ▼
Cloud API validates code → returns Master URL + Tenant info
        │
        ▼
App connects to Master via Cloudflare Tunnel
        │
        ▼
POST /api/server/login {username, password, branch_code}
        │
        ▼
Master validates credentials → returns JWT + user data + settings
        │
        ▼
All subsequent queries use: Authorization: Bearer <token>
        │
        ▼
Read-Only SQL Tunnel: POST /api/server/query {sql: "SELECT ..."}
```

---

## 📊 Database Schema (Key Tables)

| Table | Purpose |
|-------|---------|
| `tenants` | Companies using the system (multi-tenant isolation) |
| `branches` | Remote branch locations |
| `users` / `roles` / `permissions` | Access control |
| `products` / `product_batches` | Inventory with expiry tracking |
| `customers` / `suppliers` | Trading partners with balances |
| `sale_invoices` / `purchase_invoices` | Transaction documents |
| `treasury_transactions` | Unified cash flow ledger |
| `customer_transactions` | Customer account movements |
| `inventory_movements` | Stock movement audit trail |
| `employees` | HR records with payroll fields |
| `profit_tiers` / `discount_tiers` | Dynamic pricing configuration |
| `settings` | Per-tenant system configuration |
| `audit_logs` | Complete operation audit trail |

---

## 🌐 API Endpoints

| Endpoint | Method | Auth | Description |
|----------|--------|------|-------------|
| `/api/server/status` | GET | ❌ | Server health check |
| `/api/server/init-info` | GET | ❌ | Tenant info + user list (pre-login) |
| `/api/server/login` | POST | ❌ | Authenticate → JWT token |
| `/api/server/query` | POST | ✅ | Execute read-only SQL |
| `/api/server/table/<name>` | GET | ✅ | Fetch full table |
| `/api/server/download-db` | GET | ✅ | Download database backup |
| `/api/server/sync-branches` | POST | ✅ | Trigger branch sync |

---

## ⚙️ Configuration

Key settings are stored in the `settings` table per tenant:

| Setting | Description | Default |
|---------|-------------|---------|
| `company_name` | Company display name | Talvo |
| `company_arabic_name` | Arabic company name | تالفو |
| `enable_discount_tiers` | Auto-tier classification | true |
| `apply_best_discount_only` | No discount stacking | true |
| `low_stock_threshold` | Alert threshold | 10 |
| `overdue_exemption_limit` | Min amount for late fees | 0 |

---

## 📱 Mobile App — Connection Methods

| Method | When to Use |
|--------|------------|
| **Branch Code** (`BR-XXXXXXXX`) | Standard branch access (recommended) |
| **License Key** (32 chars) | Direct master access |
| **Direct URL** (`https://xxx.trycloudflare.com`) | Manual server URL |
| **Demo Mode** | Explore without a server (seeded data) |

---

## 🛡️ Security Notes

- All remote queries are **read-only** (regex-validated server-side)
- DDL operations (`DROP`, `ALTER`, `TRUNCATE`) are **blocked**
- JWT tokens expire after **7 days**
- Passwords hashed with **werkzeug (PBKDF2)**
- Cloudflare Tunnel provides **end-to-end encryption**
- No database credentials exposed to clients
- Branch heartbeat detects **offline/stale connections**

---

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feat/my-feature`
3. Commit changes: `git commit -m "feat: add my feature"`
4. Push to branch: `git push origin feat/my-feature`
5. Open a Pull Request

### Commit Convention

| Prefix | Usage |
|--------|-------|
| `feat:` | New feature |
| `fix:` | Bug fix |
| `docs:` | Documentation only |
| `style:` | Formatting, no code change |
| `refactor:` | Code restructuring |
| `perf:` | Performance improvement |
| `test:` | Adding tests |
| `chore:` | Build process, dependencies |

---

## 📄 License

This is a **commercial, proprietary** application. All rights reserved.

© 2026 Talvo. Built for medical supply distribution excellence.

---

## 📞 Support

For issues, questions, or feature requests, please open an issue on this repository.

---

<div align="center">

**Built with ❤️ for the medical supply industry**

`Python` · `PyQt5` · `Flask` · `SQLAlchemy` · `Flutter` · `Cloudflare`

</div>