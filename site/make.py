from pathlib import Path
import base64
import html
import json
import subprocess

p = Path(__file__).resolve().parent
engine = p.parent / 'engine'
version = '0.28.25'


def download_links(page):
    return (page.replace('__DOWNLOAD__', f'/downloads/Zerkalo-{version}-arm64-notarized.zip')
                .replace('__FILENAME__', f'Zerkalo-{version}.zip'))


def svg(name):
    return 'data:image/svg+xml;base64,' + base64.b64encode((p / name).read_bytes()).decode()


# Compute the examples with the shipping decoder without sending the full
# dictionary and typing engine to every visitor.
script = (engine / 'engine.js').read_text() + """
const read = name => require('fs').readFileSync(name, 'utf8');
const decoder=makeDecoder(read('words.txt').trim(), false, JSON.parse(read('context.json')));
const matches={};
for(const context of ['hello','I']){
 const [,,first,second]=decoder.decode('ooulk',context+' ',false,true,true);
 if([first,second].sort().join(',')!=='world,would')throw Error('Review the story examples');
 matches[context]=first;
}
console.log(JSON.stringify(matches));
"""
matches = subprocess.check_output(['node', '-'], input=script, cwd=engine, text=True)
if json.loads(matches) != {'hello': 'world', 'I': 'would'}:
    raise ValueError('The decoder ranking changed. Update the story before publishing.')
s = download_links((p / 'home.in').read_text())
for tag, name in {'STYLES': 'style.css', 'STORY_CSS': 'story.css',
                  'WEAVE': 'weave.js', 'STORY': 'story.js'}.items():
    s = s.replace('__' + tag + '__', (p / name).read_text())
s = s.replace('__MATCHES__', matches.strip())
credits = (
    (engine / 'Credits.txt').read_text()
    + '\nGitHub mark · Primer Octicons\n'
    + (p / 'Octicons-LICENSE.txt').read_text()
)
s = s.replace('__CREDITS__', html.escape(credits))
s = s.replace('__ICON__', svg('Zerkalo-Icon.svg')).replace('__MARK__', svg('Zerkalo-Ink.svg'))
(p / 'index.html').write_text(s)

for name, title in [('privacy', 'Privacy'), ('support', 'Support')]:
    template = (p / 'document.in').read_text()
    values = dict(TITLE=title, PAGE=name, CONTENT=(p / (name+'.in')).read_text(),
                  LINK='privacy policy' if name=='privacy' else 'support',
                  STYLES=(p / 'style.css').read_text(), ICON=svg('Zerkalo-Icon.svg'),
                  MARK=svg('Zerkalo-Ink.svg'))
    for tag, value in values.items():
        template = template.replace('__'+tag+'__', value)
    (p / (name+'.html')).write_text(download_links(template))
