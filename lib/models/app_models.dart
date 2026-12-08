class UserSession {
  final int id;
  final String username;
  final String fullName;
  final String role;

  UserSession({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
  });

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      role: json['role']?.toString() ?? 'CASHIER',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'fullName': fullName,
        'role': role,
      };

  bool get isAdmin => role == 'ADMIN';
}

class DashboardSummary {
  final double salesToday;
  final int transactionsToday;
  final int totalProducts;
  final int lowStockCount;
  final int activeRepairs;
  final int phonesInStock;

  DashboardSummary({
    required this.salesToday,
    required this.transactionsToday,
    required this.totalProducts,
    required this.lowStockCount,
    required this.activeRepairs,
    required this.phonesInStock,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    return DashboardSummary(
      salesToday: (json['salesToday'] as num?)?.toDouble() ?? 0.0,
      transactionsToday: (json['transactionsToday'] as num?)?.toInt() ?? 0,
      totalProducts: (json['totalProducts'] as num?)?.toInt() ?? 0,
      lowStockCount: (json['lowStockCount'] as num?)?.toInt() ?? 0,
      activeRepairs: (json['activeRepairs'] as num?)?.toInt() ?? 0,
      phonesInStock: (json['phonesInStock'] as num?)?.toInt() ?? 0,
    );
  }
}

class ProductPackagingItem {
  final int? id;
  final String name;
  final double conversionFactor;
  final double sellingPrice;
  final String? barcode;

  ProductPackagingItem({
    this.id,
    required this.name,
    required this.conversionFactor,
    required this.sellingPrice,
    this.barcode,
  });

  factory ProductPackagingItem.fromJson(Map<String, dynamic> json) {
    return ProductPackagingItem(
      id: (json['id'] as num?)?.toInt(),
      name: json['name']?.toString() ?? '',
      conversionFactor: (json['conversionFactor'] as num?)?.toDouble() ?? 1.0,
      sellingPrice: (json['sellingPrice'] as num?)?.toDouble() ?? 0.0,
      barcode: json['barcode']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'conversionFactor': conversionFactor,
        'sellingPrice': sellingPrice,
        if (barcode != null && barcode!.isNotEmpty) 'barcode': barcode,
      };
}

class ProductItem {
  final int id;
  final String name;
  final String? reference;
  final String? barcode;
  final double purchasePrice;
  final double sellingPrice;
  final double minSellingPrice;
  final double stockQuantity;
  final double minStockAlert;
  final double tvaRate;
  final int? categoryId;
  final String category;
  final String unit;
  final String unitSymbol;
  final String? baseUnitLabel;
  final List<ProductPackagingItem> packagings;
  final String? imagePath;
  final String? imageUrl;
  final bool active;

  ProductItem({
    required this.id,
    required this.name,
    required this.reference,
    required this.barcode,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.minSellingPrice,
    required this.stockQuantity,
    required this.minStockAlert,
    this.tvaRate = 0.0,
    required this.categoryId,
    required this.category,
    this.unit = 'PIECE',
    this.unitSymbol = 'pcs',
    this.baseUnitLabel,
    this.packagings = const [],
    required this.imagePath,
    this.imageUrl,
    required this.active,
  });

  double get sellingPriceTtc => sellingPrice * (1 + (tvaRate / 100));
  double get minSellingPriceTtc => minSellingPrice * (1 + (tvaRate / 100));
  double get profitHt => sellingPrice - purchasePrice;
  double get marginPercent => sellingPrice > 0 ? ((sellingPrice - purchasePrice) / sellingPrice) * 100 : 0.0;

  factory ProductItem.fromJson(Map<String, dynamic> json) {
    final rawPacks = json['packagings'];
    final parsedPacks = rawPacks is List
        ? rawPacks
            .whereType<Map<String, dynamic>>()
            .map(ProductPackagingItem.fromJson)
            .toList()
        : <ProductPackagingItem>[];

    return ProductItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      reference: json['reference']?.toString(),
      barcode: json['barcode']?.toString(),
      purchasePrice: (json['purchasePrice'] as num?)?.toDouble() ?? 0.0,
      sellingPrice: (json['sellingPrice'] as num?)?.toDouble() ?? 0.0,
      minSellingPrice: (json['minSellingPrice'] as num?)?.toDouble() ?? 0.0,
      stockQuantity: (json['stockQuantity'] as num?)?.toDouble() ?? 0.0,
      minStockAlert: (json['minStockAlert'] as num?)?.toDouble() ?? 0.0,
      tvaRate: (json['tvaRate'] as num?)?.toDouble() ?? 0.0,
      categoryId: (json['categoryId'] as num?)?.toInt(),
      category: json['category']?.toString() ?? '',
      unit: json['unit']?.toString() ?? 'PIECE',
      unitSymbol: json['unitSymbol']?.toString() ?? 'pcs',
      baseUnitLabel: json['baseUnitLabel']?.toString(),
      packagings: parsedPacks,
      imagePath: json['imagePath']?.toString(),
      imageUrl: json['imageUrl']?.toString() ?? (json['imagePath'] != null ? json['imagePath'].toString() : null),
      active: json['active'] == true,
    );
  }
}

class CategoryItem {
  final int id;
  final String name;
  final String? description;
  final String? imagePath;

  CategoryItem({
    required this.id,
    required this.name,
    this.description,
    this.imagePath,
  });

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      imagePath: json['imagePath']?.toString(),
    );
  }
}

class ClientItem {
  final int id;
  final String nom;
  final String telephone;
  final String? cin;
  final double maxCreditLimit;
  final double currentCredit;
  final double totalCredited;
  final double totalPaid;
  final bool overLimit;

  ClientItem({
    required this.id,
    required this.nom,
    required this.telephone,
    required this.cin,
    required this.maxCreditLimit,
    required this.currentCredit,
    required this.totalCredited,
    required this.totalPaid,
    required this.overLimit,
  });

  factory ClientItem.fromJson(Map<String, dynamic> json) {
    return ClientItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nom: json['nom']?.toString() ?? '',
      telephone: json['telephone']?.toString() ?? '',
      cin: json['cin']?.toString(),
      maxCreditLimit: (json['maxCreditLimit'] as num?)?.toDouble() ?? 0.0,
      currentCredit: (json['currentCredit'] as num?)?.toDouble() ?? 0.0,
      totalCredited: (json['totalCredited'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['totalPaid'] as num?)?.toDouble() ?? 0.0,
      overLimit: json['overLimit'] == true,
    );
  }
}

class ClientDetail {
  final ClientItem client;
  final double currentCredit;
  final double maxCreditLimit;
  final bool overLimit;
  final int invoiceCount;
  final int repairCount;
  final double totalSpent;

  ClientDetail({
    required this.client,
    required this.currentCredit,
    required this.maxCreditLimit,
    required this.overLimit,
    required this.invoiceCount,
    required this.repairCount,
    required this.totalSpent,
  });

  factory ClientDetail.fromJson(Map<String, dynamic> json) {
    return ClientDetail(
      client: ClientItem.fromJson(json['client']),
      currentCredit: (json['currentCredit'] as num?)?.toDouble() ?? 0.0,
      maxCreditLimit: (json['maxCreditLimit'] as num?)?.toDouble() ?? 0.0,
      overLimit: json['overLimit'] == true,
      invoiceCount: (json['invoiceCount'] as num?)?.toInt() ?? 0,
      repairCount: (json['repairCount'] as num?)?.toInt() ?? 0,
      totalSpent: (json['totalSpent'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class CreditMovementItem {
  final int id;
  final String type;
  final double amount;
  final double balanceAfter;
  final String date;
  final String reference;
  final String description;

  CreditMovementItem({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.date,
    required this.reference,
    required this.description,
  });

  factory CreditMovementItem.fromJson(Map<String, dynamic> json) {
    return CreditMovementItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: json['type']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      balanceAfter: (json['balanceAfter'] as num?)?.toDouble() ?? 0.0,
      date: json['date']?.toString() ?? '',
      reference: json['reference']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }

  bool get isPayment => type == 'PAYMENT';
}

class FactureItem {
  final int id;
  final String code;
  final String date;
  final int? clientId;
  final String clientName;
  final String caissier;
  final double subtotal;
  final double discount;
  final double totalAmount;
  final double totalWithTva;
  final double amountPaid;
  final double remainingAmount;
  final String paymentMethod;
  final String paymentStatus;
  final String factureStatut;
  final String type;

  FactureItem({
    required this.id,
    required this.code,
    required this.date,
    required this.clientId,
    required this.clientName,
    required this.caissier,
    required this.subtotal,
    required this.discount,
    required this.totalAmount,
    required this.totalWithTva,
    required this.amountPaid,
    required this.remainingAmount,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.factureStatut,
    required this.type,
  });

  factory FactureItem.fromJson(Map<String, dynamic> json) {
    return FactureItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      clientId: (json['clientId'] as num?)?.toInt(),
      clientName: json['clientName']?.toString() ?? '',
      caissier: json['caissier']?.toString() ?? '',
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      discount: (json['discount'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      totalWithTva: (json['totalWithTva'] as num?)?.toDouble() ?? 0.0,
      amountPaid: (json['amountPaid'] as num?)?.toDouble() ?? 0.0,
      remainingAmount: (json['remainingAmount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: json['paymentMethod']?.toString() ?? '',
      paymentStatus: json['paymentStatus']?.toString() ?? '',
      factureStatut: json['factureStatut']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
    );
  }

  bool get hasRemaining => remainingAmount > 0 && factureStatut != 'ANNULEE';
}

class FactureLine {
  final String itemType;
  final String description;
  final double quantity;
  final double unitPrice;
  final double discount;
  final double subTotal;

  FactureLine({
    required this.itemType,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.discount,
    required this.subTotal,
  });

  factory FactureLine.fromJson(Map<String, dynamic> json) {
    return FactureLine(
      itemType: json['itemType']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0.0,
      discount: (json['discount'] as num?)?.toDouble() ?? 0.0,
      subTotal: (json['subTotal'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class FactureDetail {
  final FactureItem facture;
  final List<FactureLine> lines;

  FactureDetail({required this.facture, required this.lines});

  factory FactureDetail.fromJson(Map<String, dynamic> json) {
    final facture = FactureItem.fromJson(json['facture']);
    final rawLines = json['lines'] as List? ?? [];
    final lines = rawLines
        .map((l) => FactureLine.fromJson(l as Map<String, dynamic>))
        .toList();
    return FactureDetail(facture: facture, lines: lines);
  }
}

class RepairItem {
  final int id;
  final String repairNumber;
  final String customerName;
  final String customerPhone;
  final String deviceBrand;
  final String deviceModel;
  final String color;
  final String serialNumber;
  final String problemDescription;
  final String diagnosis;
  final String status;
  final String paymentStatus;
  final double estimatedPrice;
  final double estimatedPriceHt;
  final double repairCost;
  final double minSellingPrice;
  final double finalPrice;
  final double advancePaid;
  final double remainingBalance;
  final String receivedAt;
  final double tvaRate;
  final String imagePath;
  final List<RepairPhotoItem> photos;

  RepairItem({
    required this.id,
    required this.repairNumber,
    required this.customerName,
    required this.customerPhone,
    required this.deviceBrand,
    required this.deviceModel,
    required this.color,
    required this.serialNumber,
    required this.problemDescription,
    required this.diagnosis,
    required this.status,
    required this.paymentStatus,
    required this.estimatedPrice,
    required this.estimatedPriceHt,
    required this.repairCost,
    required this.minSellingPrice,
    required this.finalPrice,
    required this.advancePaid,
    required this.remainingBalance,
    required this.receivedAt,
    this.tvaRate = 0,
    this.imagePath = '',
    this.photos = const [],
  });

  factory RepairItem.fromJson(Map<String, dynamic> json) {
    return RepairItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      repairNumber: json['repairNumber']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? '',
      customerPhone: json['customerPhone']?.toString() ?? '',
      deviceBrand: json['deviceBrand']?.toString() ?? '',
      deviceModel: json['deviceModel']?.toString() ?? '',
      color: json['color']?.toString() ?? '',
      serialNumber: json['serialNumber']?.toString() ?? '',
      problemDescription: json['problemDescription']?.toString() ?? '',
      diagnosis: json['diagnosis']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      paymentStatus: json['paymentStatus']?.toString() ?? '',
      estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble() ?? 0.0,
      estimatedPriceHt: (json['estimatedPriceHt'] as num?)?.toDouble() ?? 0.0,
      repairCost: (json['repairCost'] as num?)?.toDouble() ?? 0.0,
      minSellingPrice: (json['minSellingPrice'] as num?)?.toDouble() ?? 0.0,
      finalPrice: (json['finalPrice'] as num?)?.toDouble() ?? 0.0,
      advancePaid: (json['advancePaid'] as num?)?.toDouble() ?? 0.0,
      remainingBalance: (json['remainingBalance'] as num?)?.toDouble() ?? 0.0,
      receivedAt: json['receivedAt']?.toString() ?? '',
      tvaRate: (json['tvaRate'] as num?)?.toDouble() ?? 0.0,
      imagePath: json['imagePath']?.toString() ?? '',
      photos: (json['photos'] as List?)
              ?.whereType<Map>()
              .map((e) => RepairPhotoItem.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
    );
  }

  String get statusLabel {
    switch (status) {
      case 'RECEIVED':
        return 'Reçu';
      case 'IN_REPARATION':
        return 'En réparation';
      case 'READY':
        return 'Prêt à livrer';
      case 'DELIVERED':
        return 'Livré';
      case 'ANNULÉ':
        return 'Annulé';
      default:
        return status;
    }
  }
}

/// Une photo de la galerie d'un dossier SAV.
class RepairPhotoItem {
  final int id;
  final String caption;
  final String filePath;
  final String createdAt;

  const RepairPhotoItem({
    required this.id,
    this.caption = '',
    this.filePath = '',
    this.createdAt = '',
  });

  factory RepairPhotoItem.fromJson(Map<String, dynamic> json) {
    return RepairPhotoItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      caption: json['caption']?.toString() ?? '',
      filePath: json['filePath']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

class PhoneItem {
  final int id;
  final String imei;
  final String imei2;
  final String serialNumber;
  final String brand;
  final String model;
  final String storage;
  final String ram;
  final String color;
  final String condition;
  final double purchasePrice;
  final double sellingPrice;
  final double minSellingPrice;
  final double tvaRate;
  final String imagePath;
  final String status;

  PhoneItem({
    required this.id,
    required this.imei,
    required this.imei2,
    required this.serialNumber,
    required this.brand,
    required this.model,
    required this.storage,
    required this.ram,
    required this.color,
    required this.condition,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.minSellingPrice,
    this.tvaRate = 0,
    this.imagePath = '',
    required this.status,
  });

  factory PhoneItem.fromJson(Map<String, dynamic> json) {
    return PhoneItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      imei: json['imei']?.toString() ?? '',
      imei2: json['imei2']?.toString() ?? '',
      serialNumber: json['serialNumber']?.toString() ?? '',
      brand: json['brand']?.toString() ?? '',
      model: json['model']?.toString() ?? '',
      storage: json['storage']?.toString() ?? '',
      ram: json['ram']?.toString() ?? '',
      color: json['color']?.toString() ?? '',
      condition: json['condition']?.toString() ?? '',
      purchasePrice: (json['purchasePrice'] as num?)?.toDouble() ?? 0.0,
      sellingPrice: (json['sellingPrice'] as num?)?.toDouble() ?? 0.0,
      minSellingPrice: (json['minSellingPrice'] as num?)?.toDouble() ?? 0.0,
      tvaRate: (json['tvaRate'] as num?)?.toDouble() ?? 0.0,
      imagePath: json['imagePath']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
    );
  }

  String get fullName => '$brand $model${storage.isNotEmpty ? ' ($storage)' : ''}';

  String get statusLabel {
    switch (status) {
      case 'IN_STOCK':
        return 'En Stock';
      case 'RESERVED':
        return 'Réservé';
      case 'SOLD':
        return 'Vendu';
      case 'RETURNED':
        return 'Retourné';
      default:
        return status;
    }
  }
}

String appFormatMoney(double value) => value.toStringAsFixed(3);

String appFormatDate(String iso, {bool withTime = false}) {
  if (iso.isEmpty) return '';
  final date = DateTime.tryParse(iso);
  if (date == null) return iso;
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final year = date.year.toString();
  if (!withTime) return '$day/$month/$year';
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/$year $hour:$minute';
}