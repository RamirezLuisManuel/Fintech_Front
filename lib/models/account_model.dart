class CuentaModel {
  final int id;
  final String numeroCuenta;
  final double saldo;
  final double saldoRetenido;
  final double saldoDisponible;
  final bool activo;
  final String? clienteNombre;

  CuentaModel({
    required this.id,
    required this.numeroCuenta,
    required this.saldo,
    required this.saldoRetenido,
    required this.saldoDisponible,
    required this.activo,
    this.clienteNombre,
  });

  factory CuentaModel.fromJson(Map<String, dynamic> json) {
    final saldoVal = (json['saldo'] as num?)?.toDouble() ?? 0.0;
    final retenidoVal = (json['saldoRetenido'] as num?)?.toDouble() ?? 0.0;
    final dispVal = (json['saldoDisponible'] as num?)?.toDouble() ?? (saldoVal - retenidoVal);
    return CuentaModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      numeroCuenta: (json['numeroCuenta'] ?? '').toString(),
      saldo: saldoVal,
      saldoRetenido: retenidoVal,
      saldoDisponible: dispVal,
      activo: json['activo'] != false,
      clienteNombre: json['clienteNombre']?.toString(),
    );
  }
}

class UserProfileModel {
  final int usuarioId;
  final int clienteId;
  final String rol;
  final String nombreCompleto;
  final String correo;
  final String telefonoMovil;
  final String rfc;
  final String curp;
  final List<CuentaModel> cuentas;

  UserProfileModel({
    required this.usuarioId,
    required this.clienteId,
    this.rol = 'CLIENTE',
    required this.nombreCompleto,
    required this.correo,
    required this.telefonoMovil,
    required this.rfc,
    required this.curp,
    required this.cuentas,
  });

  bool get isAdmin => rol.trim().toUpperCase() == 'ADMIN';

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final rawCuentas = json['cuentas'] as List<dynamic>? ?? [];
    final partesNombre = [
      json['nombre']?.toString().trim() ?? '',
      json['segundoNombre']?.toString().trim() ?? '',
      json['apellidoPaterno']?.toString().trim() ?? '',
      json['apellidoMaterno']?.toString().trim() ?? '',
    ].where((s) => s.isNotEmpty).toList();
    final fullName = partesNombre.isNotEmpty
        ? partesNombre.join(' ')
        : (json['nombreCompleto'] ?? '').toString().trim();

    return UserProfileModel(
      usuarioId: (json['usuarioId'] as num?)?.toInt() ?? 0,
      clienteId: (json['clienteId'] as num?)?.toInt() ?? 0,
      rol: (json['rol'] ?? 'CLIENTE').toString(),
      nombreCompleto: fullName,
      correo: (json['correo'] ?? '').toString(),
      telefonoMovil: (json['telefonoMovil'] ?? '').toString(),
      rfc: (json['rfc'] ?? '').toString(),
      curp: (json['curp'] ?? '').toString(),
      cuentas: rawCuentas
          .whereType<Map<String, dynamic>>()
          .map(CuentaModel.fromJson)
          .toList(),
    );
  }
}

class AdminUserAccountModel {
  final int usuarioId;
  final int clienteId;
  final String nombreCompleto;
  final String correo;
  final String rol;
  final bool activo;
  final int cuentaId;
  final String numeroCuenta;
  final double saldo;
  final double saldoRetenido;
  final double saldoDisponible;

  AdminUserAccountModel({
    required this.usuarioId,
    required this.clienteId,
    required this.nombreCompleto,
    required this.correo,
    required this.rol,
    required this.activo,
    required this.cuentaId,
    required this.numeroCuenta,
    required this.saldo,
    required this.saldoRetenido,
    required this.saldoDisponible,
  });

  factory AdminUserAccountModel.fromJson(Map<String, dynamic> json) {
    final saldoVal = (json['saldo'] as num?)?.toDouble() ?? 0.0;
    final retenidoVal = (json['saldoRetenido'] as num?)?.toDouble() ?? 0.0;
    final dispVal =
        (json['saldoDisponible'] as num?)?.toDouble() ?? (saldoVal - retenidoVal);
    return AdminUserAccountModel(
      usuarioId: (json['usuarioId'] as num?)?.toInt() ?? 0,
      clienteId: (json['clienteId'] as num?)?.toInt() ?? 0,
      nombreCompleto: (json['nombreCompleto'] ?? 'Sin nombre').toString(),
      correo: (json['correo'] ?? '').toString(),
      rol: (json['rol'] ?? 'CLIENTE').toString().toUpperCase(),
      activo: json['activo'] != false,
      cuentaId: (json['cuentaId'] as num?)?.toInt() ?? 0,
      numeroCuenta: (json['numeroCuenta'] ?? '').toString(),
      saldo: saldoVal,
      saldoRetenido: retenidoVal,
      saldoDisponible: dispVal,
    );
  }
}

