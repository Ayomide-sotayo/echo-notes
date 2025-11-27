import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SubscriptionService {
  static final SubscriptionService _instance = SubscriptionService._internal();
  factory SubscriptionService() => _instance;
  SubscriptionService._internal();

  final InAppPurchase _iap = InAppPurchase.instance;
  bool _isAvailable = false;
  List<ProductDetails> _products = [];
  bool _isPremium = false;

  static const String _premiumProductId =
      'echo_notes_premium_monthly'; // Change if you wan different ID
  static const String _prefKey = 'is_premium_user';

  Future<void> init() async {
    _isAvailable = await _iap.isAvailable();
    if (!_isAvailable) return;

    const Set<String> ids = {_premiumProductId};
    final ProductDetailsResponse response = await _iap.queryProductDetails(ids);
    _products = response.productDetails;

    // Load premium status from local storage
    final prefs = await SharedPreferences.getInstance();
    _isPremium = prefs.getBool(_prefKey) ?? false;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .get();
        if (doc.exists && doc.data()?['isPremium'] == true) {
          _isPremium = true;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_prefKey, true);
        }
      } catch (e) {
        print('Error loading premium from Firestore: $e');
      }
    }
    // Listen for purchase updates
    _iap.purchaseStream.listen(_listenToPurchaseUpdated);
  }

  void _listenToPurchaseUpdated(
    List<PurchaseDetails> purchaseDetailsList,
  ) async {
    for (var purchaseDetails in purchaseDetailsList) {
      if (purchaseDetails.status == PurchaseStatus.pending) {
        // Show loading if needed
      } else {
        if (purchaseDetails.status == PurchaseStatus.error) {
          print('Purchase error: ${purchaseDetails.error}');
        } else if (purchaseDetails.status == PurchaseStatus.purchased ||
            purchaseDetails.status == PurchaseStatus.restored) {
          _isPremium = true;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_prefKey, true);

          // SYNC TO FIRESTORE
          final user = FirebaseAuth.instance.currentUser;
          if (user != null) {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .set({'isPremium': true}, SetOptions(merge: true));
          }
        }
        if (purchaseDetails.pendingCompletePurchase) {
          await _iap.completePurchase(purchaseDetails);
        }
      }
    }
  }

  Future<bool> buyPremium() async {
    if (_products.isEmpty) return false;
    final product = _products.firstWhere((p) => p.id == _premiumProductId);
    final purchaseParam = PurchaseParam(productDetails: product);
    return await _iap.buyNonConsumable(purchaseParam: purchaseParam);
  }

  bool get isPremium => _isPremium;

  Future<void> restorePurchases() async {
    await _iap.restorePurchases();
  }
}
