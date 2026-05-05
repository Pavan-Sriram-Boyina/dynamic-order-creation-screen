@IsTest
private class OrderCreationControllerTest {
    
    // --------------------------------------------------------
    // TEST SETUP: Runs once before all methods to stage data
    // --------------------------------------------------------
    @TestSetup
    static void setupTestData() {
        // 1. Create Categories
        Product_Category__c activeCategory = new Product_Category__c(Name = 'Electronics', Active__c = true);
        Product_Category__c inactiveCategory = new Product_Category__c(Name = 'Inactive Category', Active__c = false);
        insert new List<Product_Category__c>{ activeCategory, inactiveCategory };

        // 2. Create Products
        List<Product__c> productsToInsert = new List<Product__c>();
        
        // Valid products
        productsToInsert.add(new Product__c(Name = 'Laptop', Active__c = true, Product_Category__c = activeCategory.Id, Unit_Price__c = 50000));
        productsToInsert.add(new Product__c(Name = 'Mouse', Active__c = true, Product_Category__c = activeCategory.Id, Unit_Price__c = 1500));
        productsToInsert.add(new Product__c(Name = 'Pen', Active__c = true, Product_Category__c = activeCategory.Id, Unit_Price__c = 25));
        
        // Invalid/Edge-case products
        productsToInsert.add(new Product__c(Name = 'Hidden Product', Active__c = false, Product_Category__c = activeCategory.Id, Unit_Price__c = 200));
        productsToInsert.add(new Product__c(Name = 'Bad Category Product', Active__c = true, Product_Category__c = inactiveCategory.Id, Unit_Price__c = 100));
        productsToInsert.add(new Product__c(Name = 'Free Product', Active__c = true, Product_Category__c = activeCategory.Id, Unit_Price__c = 0));

        // Pagination/Search products
        for (Integer i = 0; i < 5; i++) {
            productsToInsert.add(new Product__c(
                Name = 'Product ' + i, 
                Active__c = true, 
                Product_Category__c = activeCategory.Id, 
                Unit_Price__c = 100 + i, 
                Image_URL__c = 'https://example.com/image' + i + '.jpg'
            ));
        }
        
        insert productsToInsert;
    }

    // --------------------------------------------------------
    // TEST METHODS
    // --------------------------------------------------------
    
    @IsTest
    static void createOrderCreatesParentAndChildren() {
        // Test successful order creation with multiple products
        Product__c laptop = [SELECT Id FROM Product__c WHERE Name = 'Laptop' LIMIT 1];
        Product__c mouse = [SELECT Id FROM Product__c WHERE Name = 'Mouse' LIMIT 1];

        OrderCreationController.OrderLineInput laptopLine = new OrderCreationController.OrderLineInput();
        laptopLine.productId = laptop.Id;
        laptopLine.quantity = 1;
        
        OrderCreationController.OrderLineInput mouseLine = new OrderCreationController.OrderLineInput();
        mouseLine.productId = mouse.Id;
        mouseLine.quantity = 2;

        Test.startTest();
        OrderCreationController.OrderResult result = OrderCreationController.createOrder(
            'Acme Customer',
            new List<OrderCreationController.OrderLineInput>{ laptopLine, mouseLine }
        );
        Test.stopTest();

        System.assertNotEquals(null, result.orderId, 'The order id should be returned.');
        System.assertEquals(53000, result.totalAmount, 'Total amount should be calculated correctly.');
        System.assertEquals(2, result.itemCount, 'Item count should be 2.');

        Order__c orderRecord = [SELECT Customer_Name__c, Total_Amount__c, Status__c FROM Order__c WHERE Id = :result.orderId];
        System.assertEquals('Acme Customer', orderRecord.Customer_Name__c);
        System.assertEquals(53000, orderRecord.Total_Amount__c);
        System.assertEquals('Submitted', orderRecord.Status__c);
        System.assertEquals(2, [SELECT COUNT() FROM Order_Item__c WHERE Order__c = :result.orderId]);
    }

    @IsTest
    static void duplicateProductsAreRejected() {
        // Test that duplicate products in order items are rejected
        Product__c pen = [SELECT Id FROM Product__c WHERE Name = 'Pen' LIMIT 1];

        OrderCreationController.OrderLineInput firstLine = new OrderCreationController.OrderLineInput();
        firstLine.productId = pen.Id;
        firstLine.quantity = 1;
        
        OrderCreationController.OrderLineInput duplicateLine = new OrderCreationController.OrderLineInput();
        duplicateLine.productId = pen.Id;
        duplicateLine.quantity = 3;

        try {
            OrderCreationController.createOrder(
                'Acme Customer',
                new List<OrderCreationController.OrderLineInput>{ firstLine, duplicateLine }
            );
            System.assert(false, 'Expected AuraHandledException due to duplicate products.');
        } catch (AuraHandledException e) {
            // Success: Exception was thrown. Verify database state hasn't changed.
            System.assertEquals(0, [SELECT COUNT() FROM Order__c], 'No order should be created.');
        }
    }

    @IsTest
    static void activeQueriesFilterInactiveRecords() {
        // Test that inactive categories and products are filtered out
        Product_Category__c activeCategory = [SELECT Id FROM Product_Category__c WHERE Name = 'Electronics' LIMIT 1];

        Test.startTest();
        List<OrderCreationController.CategoryOption> categories = OrderCreationController.getActiveCategories();
        List<OrderCreationController.ProductOption> products = OrderCreationController.getActiveProducts(
            activeCategory.Id, 'Laptop', null, null
        );
        Test.stopTest();

        // Ensure inactive category was filtered out
        System.assertEquals(1, categories.size());
        System.assertEquals(activeCategory.Id, categories[0].id);
        
        // Ensure inactive product was filtered out, and search worked
        System.assertEquals(1, products.size());
        System.assertEquals('Laptop', products[0].name);
        System.assertEquals('Electronics', products[0].categoryName);
        System.assertEquals(50000, products[0].unitPrice);
    }

    @IsTest
    static void getActiveProductsHandlesNullCategoryId() {
        // Test handling of null category ID parameter
        Test.startTest();
        List<OrderCreationController.ProductOption> products = OrderCreationController.getActiveProducts(null, 'test', 10, 0);
        Test.stopTest();

        System.assertEquals(0, products.size(), 'Should return empty list for null category.');
    }

    @IsTest
    static void getActiveProductsHandlesPaginationAndSearch() {
        // Test pagination and search functionality in getActiveProducts
        Product_Category__c category = [SELECT Id FROM Product_Category__c WHERE Name = 'Electronics' LIMIT 1];

        Test.startTest();
        // Test pagination
        List<OrderCreationController.ProductOption> firstPage = OrderCreationController.getActiveProducts(category.Id, 'Product', 2, 0);
        List<OrderCreationController.ProductOption> secondPage = OrderCreationController.getActiveProducts(category.Id, 'Product', 2, 2);
        
        // Test exact search
        List<OrderCreationController.ProductOption> searchResults = OrderCreationController.getActiveProducts(category.Id, 'Product 1', null, null);
        Test.stopTest();

        System.assertEquals(2, firstPage.size(), 'First page should return 2 items.');
        System.assertEquals(2, secondPage.size(), 'Second page should return 2 items.');
        System.assertEquals(1, searchResults.size(), 'Search should return exactly 1 item.');
        System.assertEquals('Product 1', searchResults[0].name);
    }

    @IsTest
    static void createOrderValidatesCustomerName() {
        // Test customer name validation (blank/null)
        try {
            OrderCreationController.createOrder('', new List<OrderCreationController.OrderLineInput>());
            System.assert(false, 'Expected validation error for blank customer name.');
        } catch (AuraHandledException e) {
            System.assertNotEquals(null, e);
        }
    }

    @IsTest
    static void createOrderValidatesLineInputs() {
        // Test validation of order line inputs (null, empty, invalid quantity)
        // Test null items
        try {
            OrderCreationController.createOrder('Customer', null);
            System.assert(false, 'Expected validation error for null items.');
        } catch (AuraHandledException e) {
            System.assertNotEquals(null, e);
        }

        // Test empty items
        try {
            OrderCreationController.createOrder('Customer', new List<OrderCreationController.OrderLineInput>());
            System.assert(false, 'Expected validation error for empty items.');
        } catch (AuraHandledException e) {
            System.assertNotEquals(null, e);
        }

        // Test invalid quantity
        Product__c product = [SELECT Id FROM Product__c WHERE Name = 'Laptop' LIMIT 1];
        OrderCreationController.OrderLineInput invalidQtyLine = new OrderCreationController.OrderLineInput();
        invalidQtyLine.productId = product.Id;
        invalidQtyLine.quantity = 0;
        
        try {
            OrderCreationController.createOrder('Customer', new List<OrderCreationController.OrderLineInput>{invalidQtyLine});
            System.assert(false, 'Expected validation error for invalid quantity.');
        } catch (AuraHandledException e) {
             System.assertNotEquals(null, e);
        }
    }

    @IsTest
    static void createOrderRejectsInactiveProducts() {
        // Test rejection of inactive products during order creation
        Product__c inactiveProduct = [SELECT Id FROM Product__c WHERE Name = 'Hidden Product' LIMIT 1];

        OrderCreationController.OrderLineInput line = new OrderCreationController.OrderLineInput();
        line.productId = inactiveProduct.Id;
        line.quantity = 1;

        try {
            OrderCreationController.createOrder('Customer', new List<OrderCreationController.OrderLineInput>{line});
            System.assert(false, 'Expected error for inactive product.');
        } catch (AuraHandledException e) {
            System.assertNotEquals(null, e);
        }
    }

    @IsTest
    static void createOrderRejectsInactiveCategory() {
        // Test rejection of products from inactive categories
        Product__c badCategoryProduct = [SELECT Id FROM Product__c WHERE Name = 'Bad Category Product' LIMIT 1];

        OrderCreationController.OrderLineInput line = new OrderCreationController.OrderLineInput();
        line.productId = badCategoryProduct.Id;
        line.quantity = 1;

        try {
            OrderCreationController.createOrder('Customer', new List<OrderCreationController.OrderLineInput>{line});
            System.assert(false, 'Expected error for inactive category.');
        } catch (AuraHandledException e) {
             System.assertNotEquals(null, e);
        }
    }

    @IsTest
    static void createOrderRejectsZeroTotal() {
        // Test rejection of orders with zero total amount
        Product__c freeProduct = [SELECT Id FROM Product__c WHERE Name = 'Free Product' LIMIT 1];

        OrderCreationController.OrderLineInput line = new OrderCreationController.OrderLineInput();
        line.productId = freeProduct.Id;
        line.quantity = 1;

        try {
            OrderCreationController.createOrder('Customer', new List<OrderCreationController.OrderLineInput>{line});
            System.assert(false, 'Expected error for zero total.');
        } catch (AuraHandledException e) {
             System.assertNotEquals(null, e);
        }
    }
}