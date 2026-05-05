import { LightningElement, wire } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getActiveCategories from "@salesforce/apex/OrderCreationController.getActiveCategories";
import getActiveProducts from "@salesforce/apex/OrderCreationController.getActiveProducts";
import createOrder from "@salesforce/apex/OrderCreationController.createOrder";

const CURRENCY_CODE = "INR";

const todayFormatted = new Date().toISOString().slice(0, 10);

export default class OrderCreation extends LightningElement {
  customerName = "";
  orderDate = todayFormatted;
  orderReference = "";
  selectedCategoryId = "";
  searchTerm = "";
  categories = [];
  products = [];
  orderItems = [];
  isLoadingProducts = false;
  isSubmitting = false;
  isLoadingMore = false;
  currentPageOffset = 0;
  pageSize = 4;
  hasMoreProducts = false;
  currencyCode = CURRENCY_CODE;

  @wire(getActiveCategories)
  wiredCategories({ data, error }) {
    if (data) {
      this.categories = data;
    } else if (error) {
      this.showToast(
        "Unable to load categories",
        this.reduceError(error),
        "error"
      );
    }
  }

  get categoryOptions() {
    return this.categories.map((category) => ({
      label: category.name,
      value: category.id
    }));
  }

  get hasProducts() {
    return this.products.length > 0;
  }

  get hasOrderItems() {
    return this.orderItems.length > 0;
  }

  get disableClearAll() {
    return !this.hasOrderItems;
  }

  get displayOrderItems() {
    return this.orderItems.map((item, index) => ({
      ...item,
      rowNumber: index + 1,
      disableDecrease: item.quantity <= 1
    }));
  }

  get isProductSearchDisabled() {
    return !this.selectedCategoryId;
  }

  get selectedCategoryName() {
    return (
      this.categories.find((category) => category.id === this.selectedCategoryId)
        ?.name || "Products"
    );
  }

  

  get grandTotal() {
    return this.orderItems.reduce((total, item) => total + item.lineTotal, 0);
  }

  get isCreateDisabled() {
    return (
      this.isSubmitting ||
      !this.customerName.trim() ||
      !this.orderDate ||
      !this.hasOrderItems ||
      this.grandTotal <= 0
    );
  }

  get missingCreateOrderFields() {
    const missing = [];

    if (!this.customerName.trim()) {
      missing.push("Customer Name");
    }
    if (!this.orderDate) {
      missing.push("Order Date");
    }
    if (!this.hasOrderItems) {
      missing.push("Add at least one product");
    }
    if (this.grandTotal <= 0 && this.hasOrderItems) {
      missing.push("Enter a valid quantity for all products");
    }

    return missing;
  }

  get createOrderTooltip() {
    if (!this.isCreateDisabled) {
      return "";
    }

    const missing = this.missingCreateOrderFields;
    if (missing.length === 0) {
      return "Complete all required fields to activate Create Order.";
    }

    return `Complete: ${missing.join(", ")}`;
  }

  get productEmptyMessage() {
    return this.selectedCategoryId
      ? "No active products found."
      : "Select a category to view products.";
  }

  handleCustomerNameChange(event) {
    this.customerName = event.target.value;
  }

  handleOrderDateChange(event) {
    this.orderDate = event.target.value;
  }

  handleOrderReferenceChange(event) {
    this.orderReference = event.target.value;
  }

  handleCategoryChange(event) {
    this.selectedCategoryId = event.detail.value;
    this.searchTerm = "";
    this.loadProducts();
  }

  handleSearchChange(event) {
    this.searchTerm = event.target.value;
    this.loadProducts();
  }

  async loadProducts() {
    if (!this.selectedCategoryId) {
      this.products = [];
      this.currentPageOffset = 0;
      this.hasMoreProducts = false;
      return;
    }

    this.currentPageOffset = 0;
    this.isLoadingProducts = true;
    try {
      this.products = await getActiveProducts({
        categoryId: this.selectedCategoryId,
        searchTerm: this.searchTerm,
        pageSize: this.pageSize,
        pageOffset: this.currentPageOffset
      });
      this.hasMoreProducts = this.products.length === this.pageSize;
    } catch (error) {
      this.products = [];
      this.showToast(
        "Unable to load products",
        this.reduceError(error),
        "error"
      );
    } finally {
      this.isLoadingProducts = false;
    }
  }

  async loadMoreProducts() {
    if (!this.selectedCategoryId || this.isLoadingMore) {
      return;
    }

    this.isLoadingMore = true;
    try {
      this.currentPageOffset += this.pageSize;
      const moreProducts = await getActiveProducts({
        categoryId: this.selectedCategoryId,
        searchTerm: this.searchTerm,
        pageSize: this.pageSize,
        pageOffset: this.currentPageOffset
      });

      if (moreProducts.length === 0) {
        this.showToast(
          "No more products",
          "You have reached the end of the product list.",
          "info"
        );
        this.currentPageOffset -= this.pageSize;
        return;
      }

      this.products = [...this.products, ...moreProducts];
      this.hasMoreProducts = moreProducts.length === this.pageSize;
    } catch (error) {
      this.showToast(
        "Unable to load more products",
        this.reduceError(error),
        "error"
      );
      this.currentPageOffset -= this.pageSize;
    } finally {
      this.isLoadingMore = false;
    }
  }

  handleAddProduct(event) {
    const productId = event.currentTarget.dataset.productId;
    const product = this.products.find(
      (candidate) => candidate.id === productId
    );
    if (!product) {
      return;
    }

    const existingItem = this.orderItems.find(
      (item) => item.productId === productId
    );
    if (existingItem) {
      
      this.orderItems = this.orderItems.map((item) => {
        return item.productId === productId
          ? this.buildOrderItem(
              item.productId,
              item.productName,
              item.unitPrice,
              item.quantity + 1,
              item.categoryName
            )
          : item;
      });
      this.showToast(
        "Quantity updated",
        `${product.name} is already in the order. Quantity increased by 1.`,
        "info"
      );
      return;
    }
    this.orderItems = [
      ...this.orderItems,
      this.buildOrderItem(
        product.id,
        product.name,
        Number(product.unitPrice),
        1,
        product.categoryName || "",
        product.imageUrl
      )
    ];
  }

  handleQuantityChange(event) {
    const productId = event.currentTarget.dataset.productId;
    const quantity = Number(event.detail.value);

    if (quantity < 1) {
      return;
    }

    this.orderItems = this.orderItems.map((item) => {
      return item.productId === productId
        ? this.buildOrderItem(
            item.productId,
            item.productName,
            item.unitPrice,
            quantity,
            item.categoryName,
            item.imageUrl
          )
        : item;
    });
  }

  handleIncreaseQuantity(event) {
    const productId = event.currentTarget.dataset.productId;
    this.orderItems = this.orderItems.map((item) => {
      return item.productId === productId
        ? this.buildOrderItem(
            item.productId,
            item.productName,
            item.unitPrice,
            item.quantity + 1,
            item.categoryName,
            item.imageUrl
          )
        : item;
    });
  }

  handleDecreaseQuantity(event) {
    const productId = event.currentTarget.dataset.productId;
    this.orderItems = this.orderItems.map((item) => {
      if (item.productId !== productId) {
        return item;
      }
      const nextQuantity = Math.max(1, item.quantity - 1);
      return this.buildOrderItem(
        item.productId,
        item.productName,
        item.unitPrice,
        nextQuantity,
        item.categoryName
      );
    });
  }

  handleRemoveProduct(event) {
    const productId = event.currentTarget.dataset.productId;
    this.orderItems = this.orderItems.filter(
      (item) => item.productId !== productId
    );
  }

  handleCancel() {
    this.customerName = "";
    this.orderDate = todayFormatted;
    this.orderReference = "";
    this.selectedCategoryId = "";
    this.searchTerm = "";
    this.products = [];
    this.orderItems = [];
    this.hasMoreProducts = false;
    this.currentPageOffset = 0;
  }

  handleClearAll() {
    this.orderItems = [];
  }

  

  async handleCreateOrder() {
    if (!this.validateBeforeSubmit()) {
      return;
    }

    this.isSubmitting = true;
    try {
      const result = await createOrder({
        customerName: this.customerName,
        items: this.orderItems.map((item) => ({
          productId: item.productId,
          quantity: item.quantity
        }))
      });
      this.showToast(
        "Order created",
        `Created ${result.itemCount} item(s) with total ${this.formatCurrency(result.totalAmount)}.`,
        "success"
      );
      this.customerName = "";
      this.products = [];
      this.selectedCategoryId = "";
      this.orderItems = [];
      this.orderReference = "";
      this.orderDate = todayFormatted;
      this.hasMoreProducts = false;
      this.currentPageOffset = 0;
      this.isLoadingMore = false;
    

    } catch (error) {
      this.showToast("Order was not created", this.reduceError(error), "error");
    } finally {
      this.isSubmitting = false;
    }
  }

  validateBeforeSubmit() {
    const customerInput = this.template.querySelector(
      '[data-id="customerName"]'
    );
    if (customerInput) {
      customerInput.reportValidity();
    }

    if (!this.customerName.trim()) {
      this.showToast(
        "Customer name required",
        "Enter a customer name before creating the order.",
        "error"
      );
      return false;
    }
    if (!this.hasOrderItems) {
      this.showToast(
        "Add products",
        "Add at least one product before creating the order.",
        "error"
      );
      return false;
    }
    if (
      this.orderItems.some(
        (item) => !Number.isFinite(item.quantity) || item.quantity <= 0
      )
    ) {
      this.showToast(
        "Invalid quantity",
        "Quantity must be greater than zero for every product.",
        "error"
      );
      return false;
    }
    if (this.grandTotal <= 0) {
      this.showToast(
        "Invalid total",
        "Order total must be greater than zero.",
        "error"
      );
      return false;
    }
    return true;
  }

  buildOrderItem(productId, productName, unitPrice, quantity, categoryName = "", imageUrl = "") {
    const normalizedQuantity = Number(quantity);
    const normalizedUnitPrice = Number(unitPrice);
    return {
      productId,
      productName,
      categoryName,
      unitPrice: normalizedUnitPrice,
      quantity: normalizedQuantity,
      lineTotal: normalizedUnitPrice * normalizedQuantity,
      imageUrl
    };
  }

  formatCurrency(amount) {
    return new Intl.NumberFormat("en-IN", {
      style: "currency",
      currency: CURRENCY_CODE
    }).format(amount);
  }

  showToast(title, message, variant) {
    this.dispatchEvent(
      new ShowToastEvent({
        title,
        message,
        variant
      })
    );
  }

  reduceError(error) {
    if (Array.isArray(error?.body)) {
      return error.body.map((item) => item.message).join(", ");
    }
    return (
      error?.body?.message ||
      error?.message ||
      "Unexpected error. Please try again."
    );
  }
}
