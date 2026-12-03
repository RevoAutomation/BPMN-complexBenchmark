import unittest

from benchmarks.resource_report import Window, parse_trace, resource_report, result_summary
from benchmarks.portable.benchmark_profiles import timed_name


class ResourceReportTests(unittest.TestCase):
    def test_timing_profiles_require_both_exact_durations(self):
        self.assertEqual(timed_name("BPMN-Simple-A", 15, 60), "BPMN-Simple-A-1M")
        self.assertEqual(timed_name("BPMN-Broker", 60, 600), "BPMN-Broker-10M")
        self.assertEqual(timed_name("BPMN-Simple-A", 60, 60), "BPMN-Simple-A")

    def setUp(self):
        self.window = Window(0, 1000, 3000)
        self.trace = parse_trace([
            "sample 1000 1000 0 4194304",
            "io 1000 10 5 40960 20480",
            "sample 3000 3000 2000 8388608",
            "io 3000 12 11 49152 45056",
        ], self.window)

    def test_normalizes_combined_services(self):
        report = resource_report(self.window, {"engine": self.trace, "store": self.trace},
                                 4, "process_instance", True, False, {})
        self.assertEqual(result_summary(report), {
            "instances": 4,
            "instances_per_second": 2,
            "cpu_ms_per_instance": 1,
            "cpu_cycles_per_instance": None,
            "ram_mean_mib": 12,
            "ram_sampled_peak_mib": 16,
            "block_read_iops": 2,
            "block_write_iops": 6,
            "ram_mib_seconds_per_instance": 6,
            "block_io_ops_per_instance": 4,
        })
        self.assertEqual(report["services"]["total"]["block_iops"], 8)
        self.assertEqual(report["services"]["total"]["block_read_iops"], 2)
        self.assertEqual(report["services"]["total"]["block_write_iops"], 6)

    def test_broker_instance_summary_retains_primary_cycle_count(self):
        report = resource_report(self.window, {"engine": self.trace},
                                 2, "settled_trade_cycle", True, False, {"bpmn_process": 8})
        self.assertEqual(report["completed"], 2)
        self.assertEqual(result_summary(report)["instances_per_second"], 4)
        self.assertEqual(result_summary(report)["block_io_ops_per_instance"], 1)

    def test_cpu_cycles_use_the_broker_instance_count(self):
        trace = self.trace | {"cycles": 80, "ratio": 1.0}
        report = resource_report(self.window, {"engine": trace}, 2,
                                 "settled_trade_cycle", True, True, {"bpmn_process": 8})
        self.assertEqual(report["services"]["total"]["cpu_cycles_per_completion"], 40)
        self.assertEqual(result_summary(report)["cpu_cycles_per_instance"], 10)

    def test_unavailable_io_and_invalid_runs_have_no_score(self):
        report = resource_report(self.window, {"engine": self.trace, "store": self.trace | {"io": None}},
                                 4, "booked_invoice", True, False, {})
        self.assertIsNone(result_summary(report)["block_io_ops_per_instance"])
        self.assertIsNone(report["services"]["total"]["block_read_ops"])
        self.assertIsNone(result_summary(report)["block_read_iops"])
        self.assertIsNone(result_summary(report)["block_write_iops"])
        invalid = resource_report(self.window, {"engine": self.trace}, 4,
                                  "booked_invoice", False, False, {})
        self.assertTrue(all(value is None for value in result_summary(invalid).values()))
