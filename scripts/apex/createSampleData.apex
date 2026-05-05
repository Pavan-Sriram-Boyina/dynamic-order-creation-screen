List<Product_Category__c> categories = new List<Product_Category__c>{
  new Product_Category__c(Name = 'Electronics'),
  new Product_Category__c(Name = 'Furniture'),
  new Product_Category__c(Name = 'Stationery'),
  new Product_Category__c(Name = 'Inactive Category')
};
for (Product_Category__c category : categories) {
  category.put('Active__c', category.Name != 'Inactive Category');
}
insert categories;

Map<String, Id> categoryIdsByName = new Map<String, Id>();
for (Product_Category__c category : categories) {
  categoryIdsByName.put(category.Name, category.Id);
}

List<Product__c> products = new List<Product__c>{
  new Product__c(
    Name = 'Laptop',
    Product_Category__c = categoryIdsByName.get('Electronics'),
    Unit_Price__c = 65000
  ),
  new Product__c(
    Name = 'Wireless Mouse',
    Product_Category__c = categoryIdsByName.get('Electronics'),
    Unit_Price__c = 1200
  ),
  new Product__c(
    Name = 'Monitor',
    Product_Category__c = categoryIdsByName.get('Electronics'),
    Unit_Price__c = 15000
  ),
  new Product__c(
    Name = 'Office Chair',
    Product_Category__c = categoryIdsByName.get('Furniture'),
    Unit_Price__c = 8500
  ),
  new Product__c(
    Name = 'Standing Desk',
    Product_Category__c = categoryIdsByName.get('Furniture'),
    Unit_Price__c = 32000
  ),
  new Product__c(
    Name = 'Notebook Pack',
    Product_Category__c = categoryIdsByName.get('Stationery'),
    Unit_Price__c = 300
  ),
  new Product__c(
    Name = 'Inactive Product',
    Product_Category__c = categoryIdsByName.get('Electronics'),
    Unit_Price__c = 999
  )
};
for (Product__c product : products) {
  product.put('Active__c', product.Name != 'Inactive Product');
}
insert products;
