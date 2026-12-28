# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Builds web/terms/index.html from the Terms of Service in Markdown.

Usage: python3 tools/md2terms.py <terms.md> <page-with-head.html> > web/terms/index.html

Takes the <head> and page start from the second file (up to <main>), sets
the title and description for the Terms page, and turns the small Markdown
subset the Terms use (## headings, "- " lists, "> " boxes, **bold**, _italic_
and https links) into HTML. Prints the page to standard output.
"""
import sys,html,re
md=open(sys.argv[1],encoding='utf-8').read().splitlines()
def inline(t):
    """Escapes one line of text and converts its inline Markdown to HTML.

    Handles **bold**, _italic_, [text](https://...) links, and links the
    plain paths /llms.txt and /fees/. Returns the HTML string.
    """
    t=html.escape(t,quote=False)
    t=re.sub(r'\*\*(.+?)\*\*',r'<strong>\1</strong>',t)
    t=re.sub(r'(?<![\w*])_(.+?)_(?!\w)',r'<em>\1</em>',t)
    t=re.sub(r'\[([^\]]+)\]\((https://[^)\s]+)\)',r'<a href="\2">\1</a>',t)
    t=t.replace('/llms.txt','<a href="/llms.txt">/llms.txt</a>').replace('/fees/.','<a href="/fees/">/fees/</a>.')
    return t
out=[];inlist=False
for line in md:
    if line.startswith('- '):
        if not inlist: out.append('<ul>');inlist=True
        out.append('<li>'+inline(line[2:])+'</li>');continue
    if inlist: out.append('</ul>');inlist=False
    if not line.strip(): continue
    if line.startswith('## '): out.append('<h2>'+inline(line[3:])+'</h2>')
    elif line.startswith('> '): out.append('<div class="legal-box">'+inline(line[2:])+'</div>')
    elif line.startswith('_Draft'): out.append('<p class="note">'+inline(line.strip('_'))+'</p>')
    else: out.append('<p>'+inline(line)+'</p>')
if inlist: out.append('</ul>')
head=open(sys.argv[2],encoding='utf-8').read()
head=head[:head.index('<main>')+len('<main>')]
head=head.replace('<title>How AuTrade works</title>','<title>AuTrade Terms of Service</title>')
head=re.sub(r'<meta name="description" content="[^"]*">','<meta name="description" content="Terms of Service for the AuTrade.io open-source, non-custodial swap software.">',head)
head=head.replace('</style>','.open{background:#F9DCA4;padding:0 4px;border-radius:3px}\n.legal-box{border:2px solid #9C8B27;border-radius:8px;padding:12px 16px;margin:12px 0;background:#FBF6E8}\n</style>')
foot='<p><a href="/">Open the app</a> · <a href="/help/">How it works</a> · <a href="/fees/">Fees</a> · <a href="/agents/">For AI agents</a> · <a href="/llms.txt">llms.txt</a></p>\n</main>\n</body>\n</html>\n'
sys.stdout.write(head+'\n<h1>AuTrade Terms of Service</h1>\n'+'\n'.join(out)+'\n\n'+foot)
