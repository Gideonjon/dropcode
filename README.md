# DropCode

**Pay on delivery, without the cash.**

DropCode is a delivery payment platform built on Fiber Network.

It allows buyers to pay before receiving an item without immediately giving the money to the seller.

Instead, the payment is locked until the buyer receives the correct item and confirms delivery using a unique QR code.

If the buyer refuses the item, the payment is cancelled and returned.

## How DropCode Works

There are three people involved:

- **Vendor:** Creates an order and sets the item price and delivery fee.
- **Buyer:** Pays for the item before delivery. The money stays locked until delivery is confirmed.
- **Rider:** Picks up the item and delivers it to the buyer.

### Example

Imagine a buyer orders a phone worth ₦100,000.

The delivery fee is ₦5,000.

1. The vendor creates an order worth ₦105,000.
2. The buyer opens the order link and pays.
3. The payment is locked using a Fiber Network hold invoice.
4. A rider accepts the delivery.
5. The rider brings the phone to the buyer.
6. The buyer checks the phone and displays their delivery QR code.
7. The rider scans the QR code.
8. The locked ₦100,000 is released to the vendor.
9. The ₦5,000 delivery fee is paid to the rider.

**The important rule: No code, no handover.**

If the buyer refuses the item, the payment can be cancelled. If the order expires without delivery confirmation, the hold invoice expires and the funds are released according to Fiber's invoice rules.

---

## Technology Used

| Component | Technology |
|---|---|
| Mobile application | Flutter |
| Web application | Flutter Web |
| Backend | Cloudflare Workers + Hono |
| Database | Cloudflare D1 |
| Payment network | Fiber Network |
| Payment method | Hold invoices |
| QR code generation | qr_flutter |
| QR code scanning | mobile_scanner |
| Live updates | Cloudflare Durable Objects |
| Hosting | Cloudflare Workers |

### Project Structure

The Flutter application is located at the project root, not inside an `app/` folder.

```text
dropcode/
├── android/
├── ios/
├── lib/                  # Flutter application
├── web/                  # Flutter web configuration
├── pubspec.yaml
├── backend/
│   ├── src/              # Backend source code
│   │   ├── fiber.ts      # Fiber payment integration
│   │   └── hub.ts        # Live updates
│   ├── migrations/       # Database migrations
│   ├── public/
│   │   └── app/          # Built Flutter web application
│   └── wrangler.toml     # Cloudflare configuration
├── build-web.sh
└── README.md
```

---

## Understanding Fiber Network and RPC

You do not need to understand everything about Fiber to run DropCode.

Here is what you need to know.

### 1. What is Fiber Network?

Fiber is the payment network DropCode uses to transfer money between users.

Instead of immediately sending money to the seller, DropCode uses something called a **Hold Invoice**.

A hold invoice temporarily locks a payment until a specific condition is satisfied.

For DropCode, that condition is successful delivery confirmation.

### 2. What is an RPC?

RPC stands for Remote Procedure Call.

Think of it as a way for one computer program to ask another computer program to perform an action.

In this project:

- DropCode runs on Cloudflare Workers.
- Fiber runs on separate computers called nodes.
- DropCode communicates with those nodes through RPC.

For example, DropCode can tell a Fiber node:

- Create a payment invoice.
- Check whether an invoice has received money.
- Release a locked payment.
- Cancel an invoice.
- Send a payment to another node.

These instructions are sent through Fiber's JSON-RPC interface.

**You do not need to install Fiber RPC separately inside Cloudflare.** Fiber nodes run independently on computers or VPS servers, and the Cloudflare backend communicates with them over a secure connection.

### 3. What is a Fiber Node?

A Fiber node is a program that connects to the Fiber Network and manages payment channels.

For the complete DropCode payment flow, we use three nodes:

| Node | Purpose |
|---|---|
| Buyer node | Sends the buyer's payment |
| Vendor node | Receives and holds the payment |
| Rider node | Receives the delivery fee |

These nodes communicate through payment channels.

A payment channel is a connection that allows two Fiber nodes to transfer funds.

For the demo, the channels are:

- Buyer → Vendor
- Vendor → Rider

The channels must have enough available balance to process payments.

### 4. Do I Need Three Fiber Nodes to Run DropCode?

**No.**

DropCode has two operating modes:

**Mock Mode**

This simulates Fiber payments locally using the database.

You can:
- Create orders.
- Make payments.
- Lock payments.
- Accept deliveries.
- Scan QR codes.
- Release payments.
- Cancel orders.
- Test refunds.

You do not need a Fiber node, VPS, CKB or real payment channels.

Mock mode is the recommended way to develop and test the application.

**Live Mode**

This connects DropCode to actual Fiber nodes on the testnet.

You need:
- A buyer Fiber node.
- A vendor Fiber node.
- A rider Fiber node.
- Payment channels between the nodes.
- Testnet CKB to fund the channels.
- Secure connections between the backend and nodes.

---

## Running DropCode Locally

### Requirements

Install the following:

- Node.js 18 or newer.
- npm.
- Flutter 3.22 or newer.
- Cloudflare Wrangler CLI.

### Step 1: Start the Backend

Open your terminal in the DropCode project folder.

```bash
cd backend
npm install
```

Create the local database:

```bash
npm run db:migrate:local
```

Start the backend:

```bash
npm run dev
```

Your backend should now be running at:

`http://localhost:8787`

Mock mode is enabled by default.

### Step 2: Start the Flutter Application

Open another terminal.

Go to your DropCode project root:

```bash
cd ~/Developer/dropcode
```

Install Flutter dependencies:

```bash
flutter pub get
```

Run the application in Chrome:

```bash
flutter run -d chrome --dart-define=API_BASE=http://localhost:8787
```

### Step 3: Test All Three Roles

You can test the complete delivery process using three browser profiles.

Open three separate browser sessions:

1. Sign in as a vendor using one phone number.
2. Sign in as a buyer using another phone number.
3. Sign in as a rider using a third phone number.

Now test the complete process:

1. Vendor creates an order.
2. Buyer opens the order link.
3. Buyer makes a payment.
4. Rider accepts the delivery.
5. Buyer displays the QR code.
6. Rider scans the QR code.
7. Vendor receives payment.
8. Rider receives the delivery fee.

You can test this entire process without connecting to Fiber's real network.

---

## Testing the Backend

To run the end-to-end tests:

```bash
cd backend
npm run test:e2e
```

There is also an optional local Fiber simulator.

It starts three stand-in Fiber nodes on your computer:

```bash
npm run mock:fiber
```

These simulated nodes use the documented Fiber invoice rules and allow you to test the live integration flow without deploying real Fiber nodes.

---

## Connecting Real Fiber Nodes

This section is only necessary when you want to demonstrate actual Fiber Network payments.

You do not need to do this for ordinary local development.

### Step 1: Get Three Fiber Nodes

You need three running Fiber Network nodes.

They can run on separate VPS servers or on suitable servers you control.

Assign one to each role:

- Buyer
- Vendor
- Rider

### Step 2: Connect the Nodes

Create payment channels between:

- Buyer and Vendor.
- Vendor and Rider.

Fund the channels with testnet CKB.

You must also make a small test payment through each channel first. This ensures that the receiving side has available balance.

### Step 3: Give Cloudflare Secure Access to the Nodes

Your backend runs on Cloudflare Workers, while Fiber nodes run outside Cloudflare.

They need a secure way to communicate.

We use **Cloudflare Tunnel** for this.

Think of Cloudflare Tunnel as a secure connection between your Cloudflare backend and your Fiber servers.

You will need to:

1. Install `cloudflared` on the machines running your Fiber nodes.
2. Create a Cloudflare Tunnel.
3. Connect each node's RPC service to its tunnel.
4. Protect the connection using Cloudflare Access or another supported authentication method.

Never expose your Fiber RPC endpoints publicly without authentication. Anyone with access to an unprotected RPC endpoint could potentially move funds.

### Step 4: Connect the Backend to Your Nodes

Go to the backend folder:

```bash
cd backend
```

Save the three node addresses as Cloudflare secrets:

```bash
npx wrangler secret put FIBER_BUYER_RPC
npx wrangler secret put FIBER_VENDOR_RPC
npx wrangler secret put FIBER_RIDER_RPC
```

Each command asks you to enter the corresponding secure RPC address.

If you use a shared bearer token for authentication:

```bash
npx wrangler secret put FIBER_RPC_TOKEN
```

These secrets allow your backend to communicate with the three Fiber nodes.

### Step 5: Enable Live Mode

Open `backend/wrangler.toml`.

Find the Fiber mode configuration and change it to:

```toml
FIBER_MODE = "live"
```

The backend will now use the real Fiber nodes instead of the local payment simulator.

---

## Deploying DropCode to Cloudflare

DropCode uses one Cloudflare Worker to serve:

| URL | Purpose |
|---|---|
| `/` | Landing page |
| `/app/` | Flutter application |
| `/api/*` | Backend API |

### Step 1: Log in to Cloudflare

```bash
cd backend
npx wrangler login
```

### Step 2: Create the Database

```bash
npx wrangler d1 create dropcode
```

Copy the database ID returned by Cloudflare.

Open `backend/wrangler.toml` and replace the database ID with the one Cloudflare provided.

### Step 3: Apply Database Migrations

```bash
npm run db:migrate:remote
```

### Step 4: Build the Flutter Web Application

Return to the project root:

```bash
cd ..
```

Run:

```bash
./build-web.sh
```

This builds the Flutter application and copies the generated files into:

`backend/public/app/`

### Step 5: Deploy

```bash
cd backend
npx wrangler deploy
```

Cloudflare will provide your deployed Worker URL.

For example:

`https://dropcode.your-subdomain.workers.dev`

Your application will be accessible at:

- Landing page: `https://dropcode.your-subdomain.workers.dev/`
- Web application: `https://dropcode.your-subdomain.workers.dev/app/`
- Backend health: `https://dropcode.your-subdomain.workers.dev/api/health`

---

## Building Mobile Applications

Once the backend is deployed, build the Android application:

```bash
cd ~/Developer/dropcode

flutter build apk --dart-define=API_BASE=https://dropcode.your-subdomain.workers.dev
```

For iOS:

```bash
flutter build ios --dart-define=API_BASE=https://dropcode.your-subdomain.workers.dev
```

Replace the example URL with your actual Cloudflare Worker URL.

---

## API Endpoints

All endpoints require a Bearer authentication token except authentication, health checks and configuration.

| Method | Endpoint | Purpose |
|---|---|---|
| POST | `/api/auth` | Register or sign in |
| GET | `/api/me` | Get current user |
| GET | `/api/orders` | Get user's orders |
| POST | `/api/orders` | Create an order |
| GET | `/api/orders/:idOrCode` | Get order details |
| POST | `/api/orders/:id/checkout` | Pay and lock payment |
| POST | `/api/orders/:id/accept` | Rider accepts delivery |
| POST | `/api/orders/:id/deliver` | Confirm delivery and release payment |
| POST | `/api/orders/:id/refuse` | Cancel order and request refund |
| POST | `/api/orders/:id/pay-rider` | Retry rider payment |
| GET | `/api/vendor/summary` | Vendor earnings and statistics |
| GET | `/api/ws` | Live order updates |

---

## Current Limitations

DropCode is a hackathon prototype. The following limitations should be understood before production deployment.

**1. Authentication**

Currently, users sign in with their name and phone number. SMS verification and stronger authentication must be implemented before public launch.

**2. Payment custody**

The pilot uses platform-operated Fiber nodes for the buyer, vendor and rider.

In the intended production architecture, vendors and buyers will use their own Fiber nodes or compatible wallet infrastructure. This reduces the platform's custody responsibilities.

**3. Lost delivery code**

The buyer's delivery secret is stored on their phone. If the phone is lost, the payment remains locked until the invoice expires, subject to the payment network's invoice rules.

**4. Naira conversion**

Fiber uses CKB rather than naira.

DropCode currently uses a configurable demo exchange rate to convert naira order values into CKB.

Real naira deposits and withdrawals will require a licensed payment or exchange partner.

**5. Delivery code fallback**

If the camera fails, the rider can manually enter the 64-character secret. A shorter and safer fallback is planned.

**6. Production security**

Before launch, the system needs stronger identity verification, secure secret management, transaction reconciliation, abuse prevention and appropriate payment compliance.

---

## Official Documentation

- [Fiber Network](https://www.fiber.world/)
- [Fiber Hold Invoices](https://www.fiber.world/docs/concept/payments/hold-invoice)
- [Building a Conditional Payment](https://www.fiber.world/docs/build/hold-invoice)
- [Fiber Invoice RPC Reference](https://www.fiber.world/docs/api-reference/payments/invoice)
- [Cloudflare Workers](https://developers.cloudflare.com/workers/)
- [Cloudflare D1](https://developers.cloudflare.com/d1/)
- [Flutter Documentation](https://docs.flutter.dev/)

---

**DropCode — Trust the delivery. Not just the promise.**