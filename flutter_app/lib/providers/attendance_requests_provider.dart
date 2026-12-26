import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class AttendanceRequestsProvider extends ChangeNotifier {
  final ApiService _api;
  StreamSubscription<List<AttendanceRequestModel>>? _sub;

  List<AttendanceRequestModel> _pendingRequests = [];
  List<AttendanceRequestModel> _filteredRequests = [];
  String _statusFilter = 'pending';
  bool _isLoading = false;
  String? _error;
  bool _initializedStream = false;
  Set<String> _knownPendingIds = {};
  void Function(AttendanceRequestModel newest)? onNewPendingRequest;

  AttendanceRequestsProvider(this._api);

  List<AttendanceRequestModel> get pendingRequests => _pendingRequests;
  int get pendingCount => _pendingRequests.length;
  List<AttendanceRequestModel> get requests => _filteredRequests;
  String get statusFilter => _statusFilter;
  bool get isLoading => _isLoading;
  String? get error => _error;

  void startListening() {
    if (!_api.isFirebaseMode) return;
    _sub?.cancel();
    _initializedStream = false;
    _knownPendingIds = {};
    _sub = _api.watchPendingRequests().listen(
      (list) {
        final newIds = list.map((r) => r.id).toSet();
        if (_initializedStream) {
          for (final r in list) {
            if (!_knownPendingIds.contains(r.id)) {
              onNewPendingRequest?.call(r);
              break;
            }
          }
        }
        _knownPendingIds = newIds;
        _initializedStream = true;
        _pendingRequests = list;
        if (_statusFilter == 'pending') {
          _filteredRequests = list;
        }
        notifyListeners();
      },
      onError: (e) {
        _error = e.toString();
        notifyListeners();
      },
    );
  }

  void stopListening() {
    _sub?.cancel();
    _sub = null;
    _initializedStream = false;
    _knownPendingIds = {};
    _pendingRequests = [];
    _filteredRequests = [];
    notifyListeners();
  }

  Future<void> loadRequests({String? status}) async {
    if (status != null) _statusFilter = status;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _filteredRequests = await _api.getAttendanceRequests(status: _statusFilter);
      if (_statusFilter == 'pending') {
        _pendingRequests = _filteredRequests;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> approveRequest(
    AttendanceRequestModel request, {
    String? statusOverride,
  }) async {
    await _api.approveAttendanceRequest(request, statusOverride: statusOverride);
    _pendingRequests = _pendingRequests.where((r) => r.id != request.id).toList();
    if (_statusFilter == 'pending') {
      _filteredRequests = _pendingRequests;
    } else {
      await loadRequests();
    }
    notifyListeners();
  }

  Future<void> approveAllPending() async {
    final copy = List<AttendanceRequestModel>.from(_pendingRequests);
    for (final r in copy) {
      await _api.approveAttendanceRequest(r);
    }
    await loadRequests(status: _statusFilter);
  }

  Future<void> rejectRequest(AttendanceRequestModel request) async {
    await _api.rejectAttendanceRequest(request);
    _pendingRequests = _pendingRequests.where((r) => r.id != request.id).toList();
    if (_statusFilter == 'pending') {
      _filteredRequests = _pendingRequests;
    } else {
      await loadRequests();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
