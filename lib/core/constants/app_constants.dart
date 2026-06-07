/// Core constants for the carsharing app
class AppConstants {
  // API
  static const String baseUrl = 'https://api.carsharing.app';
  static const int connectTimeout = 30000;
  static const int receiveTimeout = 30000;

  // Firebase Collections
  static const String usersCollection = 'users';
  static const String vehiclesCollection = 'vehicles';
  static const String bookingsCollection = 'bookings';
  static const String tripsCollection = 'trips';

  // Maps
  static const String mapBoxAccessToken = 'YOUR_MAPBOX_TOKEN';
  static const double defaultMapZoom = 14.0;

  // App
  static const String appName = 'CarSharing';
}
