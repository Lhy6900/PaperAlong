"""Exercise the app's paragraph matching contract without a model or a PDF."""
import json
import unittest

from flow import verified_pairs


class ParagraphPairs(unittest.TestCase):
    source = [('a', 'First paragraph'), ('b', 'Second paragraph'), ('c', 'Third paragraph')]
    drafts = ['First explanation', 'Uncertain match', 'Third explanation']

    def match(self, ids):
        pairs = [{'n': n, 'id': key} for n, key in enumerate(ids, 1)]
        return verified_pairs(json.dumps({'pairs': pairs}), self.drafts, self.source, dict)

    def test_unknown_paragraph_stays_blank(self):
        self.assertEqual(self.match(['a', '', 'c']), {'a': self.drafts[0], 'c': self.drafts[2]})

    def test_invalid_pairs_are_rejected(self):
        for ids in (['a', 'a', 'c'], ['b', 'a', 'c'], ['a', 'b', 'other'], ['a', 'b']):
            with self.subTest(ids=ids), self.assertRaises(ValueError):
                self.match(ids)


if __name__ == '__main__':
    unittest.main()
