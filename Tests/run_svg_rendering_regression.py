#!/usr/bin/env python3
"""macOS: python3 Tests/run_svg_rendering_regression.py [--benchmark] [additional.svg]

Compile the app's own SVG files (SVGHeader, SVGDocument, SVGRenderer, SVGTextRenderer, SVGCanvasView,
the Illustrator normalization, and the page of the Quick Look extension) with Tests/SVGRenderingRegression.swift and run the checks: about half
a minute, because some of them wait for a file that never ends. The additional files must look like
the fixture. No app launch, visible window, network or third-party dependency.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
sources = [root / name for name in
           ('FlowVision/Sources/Common/SVGHeader.swift', 'FlowVision/Sources/Common/SVGDocument.swift',
            'FlowVision/Sources/Common/SVGRenderer.swift', 'FlowVision/Sources/Common/SVGTextRenderer.swift',
            'FlowVision/Sources/Views/SVGCanvasView.swift', 'QuickLook/SVGPreviewPage.swift')]
image = (root / 'FlowVision/Sources/Common/ImageProcess.swift').read_text()
loader = image[image.index('func svgDataForNativeRendering('):image.index('\nextension NSImage {')]
arguments = sys.argv[1:]
benchmark = '--benchmark' in arguments
if benchmark:
    arguments.remove('--benchmark')
with tempfile.TemporaryDirectory(prefix='nami-svg-tests-') as directory:
    directory = Path(directory)
    normalization = directory / 'Normalization.swift'
    normalization.write_text('import Cocoa\n' + loader)
    main = directory / 'main.swift'
    main.write_text((root / 'Tests/SVGRenderingRegression.swift').read_text()
                    + ((root / 'Tests/SVGLoadingBenchmark.swift').read_text() if benchmark else ''))
    executable = directory / 'svg-rendering-regression'
    subprocess.run(['xcrun', 'swiftc', '-O', '-module-cache-path', str(directory / 'ModuleCache'),
                    *map(str, sources), str(normalization), str(main), '-o', str(executable)], check=True)
    sys.exit(subprocess.run([str(executable), str(root / 'Tests/Fixtures/illustrator-switch.svg'), *arguments]).returncode)
