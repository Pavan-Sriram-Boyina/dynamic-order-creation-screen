/*
 * This is the backend controller for the Dynamic Order Creation LWC.
 * It handles getting the product catalog to the UI and safely processing the final checkout.
 */
public with sharing class OrderCreationController {
  
  // DATA WRAPPERS 
  // ==========================================
  // We use these wrappers instead of sending raw Salesforce records to the UI. 
  // It flattens the data and makes it much easier to handle in JavaScript.

  public class CategoryOption {
    @AuraEnabled public Id id { get; set; }
    @AuraEnabled public String name { get; set; }

    public CategoryOption(Product_Category__c category) {
      id = category.Id;
      name = category.Name;
    }
  }

  public class ProductOption {
    @AuraEnabled public Id id { get; set; }
    @AuraEnabled public String name { get; set; }
    @AuraEnabled public String categoryName { get; set; }
    @AuraEnabled public Decimal unitPrice { get; set; }
    @AuraEnabled public String imageUrl { get; set; }

    public ProductOption(Product__c product) {
      id = product.Id;
      name = product.Name;
      categoryName = product.Product_Category__r.Name;
      unitPrice = product.Unit_Price__c;
      imageUrl = product.Image_URL__c;
    }
  }

  // This just catches the simple JSON payload coming from the LWC cart
  public class OrderLineInput {
    @AuraEnabled public Id productId { get; set; }
    @AuraEnabled public Decimal quantity { get; set; }
  }

  // What we send back to the UI after a successful save
  public class OrderResult {
    @AuraEnabled public Id orderId { get; set; }
    @AuraEnabled public Decimal totalAmount { get; set; }
    @AuraEnabled public Integer itemCount { get; set; }
  }

  

  // Grabs the active categories for the dropdown. 
  // We cache this because categories rarely change and it speeds up the initial load time.
  @AuraEnabled(cacheable=true)
  public static List<CategoryOption> getActiveCategories() {
    List<CategoryOption> options = new List<CategoryOption>();
    
    for (Product_Category__c category : [
      SELECT Id, Name
      FROM Product_Category__c
      WHERE Active__c = TRUE
      ORDER BY Name
    ]) {
      options.add(new CategoryOption(category));
    }
    return options;
  }

  // Grabs the products based on what the user is doing in the UI (searching, changing categories, clicking load more).
  @AuraEnabled
  public static List<ProductOption> getActiveProducts(
    Id categoryId,
    String searchTerm,
    Integer pageSize,
    Integer pageOffset
  ) {
    if (categoryId == null) {
      return new List<ProductOption>();
    }

    // Fallbacks just in case the UI forgets to send pagination numbers
    Integer effectivePageSize = pageSize != null && pageSize > 0 ? pageSize : 20;
    Integer effectivePageOffset = pageOffset != null && pageOffset >= 0 ? pageOffset : 0;

    // Clean the search term to prevent SOQL injection attacks
    String normalizedSearchTerm = '%' + String.escapeSingleQuotes(
        String.valueOf(searchTerm == null ? '' : searchTerm).trim()
      ) + '%';
      
    List<ProductOption> options = new List<ProductOption>();
    
    for (Product__c product : [
      SELECT Id, Name, Product_Category__c, Product_Category__r.Name, Unit_Price__c, Image_URL__c
      FROM Product__c
      WHERE Active__c = TRUE
        AND Product_Category__c = :categoryId
        AND Name LIKE :normalizedSearchTerm
      ORDER BY Name
      LIMIT :effectivePageSize
      OFFSET :effectivePageOffset
    ]) {
      options.add(new ProductOption(product));
    }
    return options;
  }

  

  // This is the main workhorse method. It takes the cart data, runs security checks, 
  // calculates the final totals, and saves everything to the database.
  @AuraEnabled
  public static OrderResult createOrder(
    String customerName,
    List<OrderLineInput> items
  ) {
    
    // 1. Basic sanity checks
    validateCustomerName(customerName);
    validateLineInputs(items);

    Set<Id> productIds = new Set<Id>();
    for (OrderLineInput item : items) {
      productIds.add(item.productId);
    }

    // 2. The Golden Rule of E-Commerce: NEVER trust the price sent from the browser!
    // We query the database to get the real, current price and ensure the product is still active.
    Map<Id, Product__c> activeProductsById = new Map<Id, Product__c>([
        SELECT Id, Name, Unit_Price__c, Active__c
        FROM Product__c
        WHERE Id IN :productIds
          AND Active__c = TRUE
          AND Product_Category__r.Active__c = TRUE
    ]);

    Decimal totalAmount = 0;
    List<Order_Item__c> orderItems = new List<Order_Item__c>();
    Set<Id> seenProductIds = new Set<Id>();

    // 3. Loop through the cart and build the child records in memory
    for (OrderLineInput item : items) {
      
      // Stop them from sending the same product twice on different rows
      if (seenProductIds.contains(item.productId)) {
        throw new AuraHandledException('Duplicate products are not allowed. Update the quantity on the existing line.');
      }
      seenProductIds.add(item.productId);

      Product__c product = activeProductsById.get(item.productId);
      if (product == null) {
        throw new AuraHandledException('One or more selected products are inactive or unavailable.');
      }

      // Calculate the total using our trusted server-side price
      Decimal lineTotal = product.Unit_Price__c * item.quantity;
      totalAmount += lineTotal;
      
      orderItems.add(new Order_Item__c(
          Product__c = item.productId,
          Quantity__c = item.quantity,
          Unit_Price__c = product.Unit_Price__c,
          Line_Total__c = lineTotal
      ));
    }

    if (totalAmount <= 0) {
      throw new AuraHandledException('Order total must be greater than zero.');
    }

    // 4. Save to the database safely
    // We use a Savepoint so if the Order_Item__c insert fails, the Order__c insert is rolled back too.
    // This prevents us from creating empty "ghost" orders in the system.
    Savepoint sp = Database.setSavepoint();

    try {
      Order__c orderRecord = new Order__c(
        Customer_Name__c = customerName.trim(),
        Order_Date__c = Date.today(),
        Status__c = 'Submitted',
        Total_Amount__c = totalAmount
      );
      
      insert as user orderRecord;

      // Now that the parent order is saved, stamp its ID onto all the child items
      for (Order_Item__c orderItem : orderItems) {
        orderItem.Order__c = orderRecord.Id;
      }
      
      insert as user orderItems;

      // Build the success payload to send back to the UI
      OrderResult result = new OrderResult();
      result.orderId = orderRecord.Id;
      result.totalAmount = totalAmount;
      result.itemCount = orderItems.size();
      
      return result;

    } catch (Exception e) {
      // Something went wrong! Roll everything back to how it was.
      Database.rollback(sp);
      throw new AuraHandledException('Failed to create order: ' + e.getMessage());
    }
  }

  // HELPERS
  private static void validateCustomerName(String customerName) {
    if (String.isBlank(customerName)) {
      throw new AuraHandledException('Customer name is required.');
    }
  }

  private static void validateLineInputs(List<OrderLineInput> items) {
    if (items == null || items.isEmpty()) {
      throw new AuraHandledException('Add at least one product before creating the order.');
    }

    for (OrderLineInput item : items) {
      if (item == null || item.productId == null) {
        throw new AuraHandledException('Each order item must include a product.');
      }
      if (item.quantity == null || item.quantity <= 0) {
        throw new AuraHandledException('Quantity must be greater than zero for every product.');
      }
    }
  }
}