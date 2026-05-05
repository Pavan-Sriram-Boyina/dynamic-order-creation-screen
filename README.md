# Dynamic Order Creation Screen

Salesforce DX implementation of the interview assignment using custom objects, Apex, and Lightning Web Components.

## Features

- Dynamic Product Category dropdown sourced from active `Product_Category__c` records.
- Product list filtered by category and optional product-name search.
- Product images displayed in cards.
- Add products from one or more categories with pagination for loading more products.
- Duplicate product handling by increasing the existing line quantity.
- Inline quantity edits with up/down arrows, remove line items, line totals, and grand total.
- Tooltip on disabled Create Order button indicating required fields.
- Create one `Order__c` parent record and bulk insert related `Order_Item__c` records.
- Client-side and server-side validation for customer name, line items, quantities, inactive products, duplicates, and zero totals.
- Loading spinner, toast messages, mobile-friendly layout, Apex test coverage.

## Metadata Included

- Custom objects:
  - `Product_Category__c`
  - `Product__c`
  - `Order__c`
  - `Order_Item__c`
- Apex:
  - `OrderCreationController`
  - `OrderCreationControllerTest`
- LWC:
  - `orderCreation`
- App and tabs:
  - `Sales App Home` tab for component review
  - Object tabs for setup/review
- Permission set:
  - `Order_Creation_User`

## Setup

1. Authenticate to a Salesforce org:

   ```bash
   sf org login web --alias orderCreationOrg --set-default
   ```

2. Deploy the source:

   ```bash
   sf project deploy start --source-dir force-app
   ```

3. Assign the permission set:

   ```bash
   sf org assign permset --name Order_Creation_User
   ```

4. Load sample data:

   ```bash
   sf apex run --file scripts/apex/createSampleData.apex
   ```

5. Open the org:

   ```bash
   sf org open
   ```

6. Add the `Order Creation` Lightning Web Component to a Lightning App Page, Home Page, or Lightning Component Tab from Lightning App Builder. The component is exposed for all three targets.

## Usage

1. Open the page or tab where the `Order Creation` component was placed.
2. Enter Customer Name.
3. Select a Product Category.
4. Search products if needed.
5. Add products using the add icon.
6. Edit quantities inline or remove rows.
7. Click **Create Order**.
8. Review created records in the Orders and Order Items tabs.

## Test

Run Apex tests after deployment:

```bash
sf apex run test --tests OrderCreationControllerTest --resultformat human --wait 10
```
