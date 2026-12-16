"""Calculator input and qalc integration with isolated state."""
import importlib.machinery
import importlib.util
from pathlib import Path
import shutil
import subprocess
import unittest

path = Path(__file__).resolve().parents[1] / 'local-bin/tiffany-calculator'
loader = importlib.machinery.SourceFileLoader('calculator_test', str(path))
spec = importlib.util.spec_from_loader(loader.name, loader)
calc = importlib.util.module_from_spec(spec)
loader.exec_module(calc)


class Calculator(unittest.TestCase):
    def test_ascii_accepts_quoted_hex_bytes_in_order(self):
        for expression, answer in (
            ('ascii("0x6e" "0x69" "0x62" "0x2f")', 'nib/'),
            ('ascii("0X6E 0x69")', 'ni'),
            ('ascii("48 69 00 ff")', r'Hi\x00\xff'),
            ('ascii("20 41 20")', ' A '),
        ):
            with self.subTest(expression=expression):
                self.assertEqual(calc.ascii_result(expression), answer)

    def test_ascii_single_byte(self):
        self.assertEqual(calc.ascii_result('ascii(110)'), 'n')
        self.assertEqual(calc.ascii_result('ascii(0x6e)'), 'n')
        self.assertEqual(calc.ascii_result('ascii(0)'), r'\x00')
        self.assertEqual(calc.ascii_result('ascii(255)'), r'\xff')

    def test_ascii_rejects_non_bytes_and_expressions(self):
        for expression in (
            'ascii(256)', 'ascii(-1)', 'ascii(True)', 'ascii(110.0)',
            'ascii("0x6")', 'ascii("0x6e0xg1")', 'ascii("0x6e" + "0x69")',
            'ascii(__import__("os"))', 'ascii(110).upper()', 'ascii(value=110)',
        ):
            with self.subTest(expression=expression):
                with self.assertRaises(ValueError):
                    calc.ascii_result(expression)

    def test_only_arithmetic_reaches_qalc(self):
        for expression in ('0xff+1', '16 to hex', 'hex(sin(1))', 'hex(16) to hex', 'sin(1)', '1 << 2',
                           '~0', '5 & 3', 'le(1, 4)', '8 km to m', '1' * 2047 + 'x'):
            with self.subTest(expression=expression):
                self.assertIsNone(calc.ascii_result(expression))
                with self.assertRaises(ValueError):
                    calc.arithmetic_expression(expression)

    def test_answer_reuse_and_clipboard(self):
        self.assertEqual(calc.arithmetic_expression('ans^2', '−3'), '(-3)^2')
        self.assertEqual(calc.arithmetic_expression('ans+1', '0x200'), '(512)+1')
        for previous in ('', 'nib/', '1 + 2'):
            with self.assertRaises(ValueError):
                calc.arithmetic_expression('ans+1', previous)
        self.assertEqual(calc.clipboard_text(' −0.75\n'), '-0.75')

    @unittest.skipUnless(shutil.which('qalc'), 'qalc not installed')
    def test_real_backend_arithmetic_and_exponentiation(self):
        for expression, answer in (
            ('110', '110'), ('21*2', '42'), ('7/2', '3.5'),
            ('(2 + 3) × 4', '20'), ('1,5 + 2', '3.5'),
            ('200*10%', '20'), ('3^3', '27'), ('2+3^2', '11'),
            ('2^-3', '0.125'), ('2^3^2', '512'),
            ('hex(0x100+0x100)', '0x200'), ('hex(16)', '0x10'),
        ):
            with self.subTest(expression=expression):
                actual = subprocess.check_output(
                    ['qalc', '-t', '-m', '3000', '--', calc.arithmetic_expression(expression)],
                    text=True, timeout=8,
                ).strip()
                self.assertEqual(actual, answer)


if __name__ == '__main__':
    unittest.main()
