import 'package:obravision_mobile/features/devices/models/hardware_kit.dart';
import 'package:obravision_mobile/features/incidents/models/incident.dart';
import 'package:obravision_mobile/features/inspection/models/corrective_action.dart';
import 'package:obravision_mobile/features/inspection/models/evidence.dart';
import 'package:obravision_mobile/features/inspection/models/inspection.dart';
import 'package:obravision_mobile/features/inspection/models/observation.dart';
import 'package:obravision_mobile/features/reports/models/report.dart';
import 'package:obravision_mobile/features/settings/models/project.dart';
import 'package:obravision_mobile/features/settings/models/supervisor.dart';

/// Everything the mock repositories share. One object keeps every screen
/// consistent: an incident resolved here shows as resolved everywhere.
class MockData {
  MockData({
    required this.supervisor,
    required this.projects,
    required this.inspections,
    required this.incidents,
    required this.evidence,
    required this.observations,
    required this.actions,
    required this.reports,
    required this.counters,
    this.kit,
  });

  factory MockData.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) build) => [
      for (final item in json[key] as List<dynamic>)
        build(item as Map<String, dynamic>),
    ];

    return MockData(
      supervisor: Supervisor.fromJson(
        json['supervisor'] as Map<String, dynamic>,
      ),
      projects: list('projects', Project.fromJson),
      inspections: list('inspections', Inspection.fromJson),
      incidents: list('incidents', Incident.fromJson),
      evidence: list('evidence', Evidence.fromJson),
      observations: list('observations', Observation.fromJson),
      actions: list('actions', CorrectiveAction.fromJson),
      reports: list('reports', Report.fromJson),
      kit: json['kit'] == null
          ? null
          : HardwareKit.fromJson(json['kit'] as Map<String, dynamic>),
      counters: (json['counters'] as Map<String, dynamic>).cast<String, int>(),
    );
  }

  Supervisor supervisor;
  List<Project> projects;
  List<Inspection> inspections;
  List<Incident> incidents;
  List<Evidence> evidence;
  List<Observation> observations;
  List<CorrectiveAction> actions;
  List<Report> reports;
  HardwareKit? kit;
  Map<String, int> counters;

  Map<String, dynamic> toJson() => {
    'supervisor': supervisor.toJson(),
    'projects': projects.map((e) => e.toJson()).toList(),
    'inspections': inspections.map((e) => e.toJson()).toList(),
    'incidents': incidents.map((e) => e.toJson()).toList(),
    'evidence': evidence.map((e) => e.toJson()).toList(),
    'observations': observations.map((e) => e.toJson()).toList(),
    'actions': actions.map((e) => e.toJson()).toList(),
    'reports': reports.map((e) => e.toJson()).toList(),
    'kit': kit?.toJson(),
    'counters': counters,
  };
}
