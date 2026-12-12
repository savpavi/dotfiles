import os
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[1] / 'bin/dot-dlcheck'


class DlcheckTests(unittest.TestCase):

    def test_reports_repeats_partials_and_duplicates_without_deleting(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            dl = tmp / 'dl'
            (dl / 'a').mkdir(parents=True)
            (dl / 'b').mkdir()
            data = os.urandom(3 << 20)
            (dl / 'a/one.bin').write_bytes(data)
            (dl / 'b/two.bin').write_bytes(data)              # same content, other folder
            (dl / 'a/other.bin').write_bytes(os.urandom(3 << 20))   # same size, other content
            (dl / 'a/clip.mp4.part').write_bytes(b'x')

            hist = tmp / 'History'
            db = sqlite3.connect(hist)
            db.execute('create table downloads (id integer, target_path text, start_time integer,'
                       ' state integer, total_bytes integer, by_ext_name text, tab_url text)')
            db.execute('create table downloads_url_chains (id integer, chain_index integer, url text)')
            t = 13400000000000000
            rows = [(1, str(dl / 'a/one.bin'), t, 1, 1, 'Userscript', ''),
                    (2, str(dl / 'a/one (1).bin'), t + 1, 1, 1, 'Userscript', ''),
                    (3, str(dl / 'x.zip'), t + 2, 2, 1, '', '')]
            db.executemany('insert into downloads values (?,?,?,?,?,?,?)', rows)
            db.executemany('insert into downloads_url_chains values (?,0,?)',
                           [(1, 'https://example.test/f'), (2, 'https://example.test/f'),
                            (3, 'https://example.test/z')])
            db.commit()
            db.close()

            env = dict(os.environ, DOT_DLCHECK_HISTORY=str(hist), DOT_DLCHECK_DIR=str(dl),
                       XDG_CACHE_HOME=str(tmp / 'cache'))
            out = subprocess.run([str(TOOL)], capture_output=True, text=True, env=env, check=True).stdout
            self.assertIn('Aynı URL birden çok kez indirilmiş: 1', out)
            self.assertIn('one (1).bin  (diskte yok)', out)
            self.assertIn('Tamamlanmamış: 1', out)
            self.assertIn('Son 24 saat: 0 indirme', out)
            self.assertIn('Son 24 saatte diske gelen (her kaynak): 3 dosya', out)
            self.assertIn('a/clip.mp4.part', out)
            self.assertIn('Birebir aynı içerik: 1 grup (1 farklı klasörler arasında)', out)
            self.assertNotIn('other.bin', out)
            self.assertTrue((dl / 'b/two.bin').exists())

            ext = subprocess.run([str(TOOL), '--source', 'browser', '--no-hash'],
                                 capture_output=True, text=True, env=env, check=True).stdout
            self.assertIn('Helium geçmişi: 1 indirme', ext)
            self.assertNotIn('Birebir', ext)


if __name__ == '__main__':
    unittest.main()
