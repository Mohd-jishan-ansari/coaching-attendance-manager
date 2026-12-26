import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class HolidaysProvider extends ChangeNotifier {
  final ApiService _api;

  List<HolidayModel> _holidays = [];
  bool _isLoading = false;
  String? _error;

  HolidaysProvider(this._api);

  List<HolidayModel> get holidays => _holidays;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadHolidays() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _holidays = await _api.getHolidays();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveHoliday({int? id, required Map<String, dynamic> payload}) async {
    if (id == null) {
      await _api.createHoliday(payload);
    } else {
      await _api.updateHoliday(id, payload);
    }
    await loadHolidays();
  }

  Future<void> deleteHoliday(int id) async {
    await _api.deleteHoliday(id);
    await loadHolidays();
  }
}
