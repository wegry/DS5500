"""Build the upstream LOO relations in a dedicated checkout."""

import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import re
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread

DBT = Path(__file__).resolve().parents[2]
SELECT = (
    "+analysis_loo_k_summary", "+analysis_loo_by_upgrade", "+analysis_loo_tests",
    "+analysis_loo_residuals", "+analysis_matching_validation",
    "+analysis_matching_validation_bootstrap", "analysis_loo_neighbor_coverage",
)


class Handler(BaseHTTPRequestHandler):
    def do_HEAD(self):
        self.serve_file(False)

    def do_GET(self):
        self.serve_file(True)

    def serve_file(self, send_data):
        path = self.server.archives.get(self.path)
        if path is None:
            self.send_error(404)
            return
        size = path.stat().st_size
        start, end = 0, size - 1
        requested = self.headers.get("Range")
        if requested:
            match = re.fullmatch(r"bytes=(\d+)-(\d*)", requested)
            if match is None:
                self.send_error(416)
                return
            start = int(match[1])
            if match[2]:
                end = min(end, int(match[2]))
            if start > end:
                self.send_error(416)
                return
        self.send_response(206 if requested else 200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", "application/zip")
        remaining = end - start + 1
        self.send_header("Content-Length", str(remaining))
        if requested:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if send_data:
            with path.open("rb") as stream:
                stream.seek(start)
                while remaining:
                    data = stream.read(min(remaining, 1024 * 1024))
                    self.wfile.write(data)
                    remaining -= len(data)


@contextmanager
def gis_urls(directory):
    if directory is None:
        yield {}
        return
    names = ("boston_buildings_url", "boston_parcels_url")
    archives = {f"/{name}.zip": directory / f"{name}.zip" for name in names}
    for path in archives.values():
        if not path.is_file():
            raise FileNotFoundError(path)
    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        server.archives = archives
        worker = Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            yield {name: f"http://127.0.0.1:{server.server_port}/{name}.zip" for name in names}
        finally:
            server.shutdown()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dbt", default="dbt", help="dbt executable")
    parser.add_argument("--gis-dir", type=Path, help="Directory containing the two downloaded GIS ZIPs")
    args = parser.parse_args()
    gis_dir = args.gis_dir.resolve() if args.gis_dir else None
    export_dir = "analysis_outputs/matching_evaluation/upstream"
    (DBT / export_dir / "weighted_district").mkdir(parents=True, exist_ok=True)
    with gis_urls(gis_dir) as urls:
        variables = json.dumps({"analysis_outputs_dir": export_dir, **urls})
        result = subprocess.run(
            [args.dbt, "build", "--profiles-dir", ".", "--threads", "4",
             "--indirect-selection", "cautious", "--vars", variables, "--select", *SELECT],
            cwd=DBT,
        )
    return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
