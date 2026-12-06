import subprocess, os, shutil, sys
W="/home/hem/Restock/.claude/worktrees/dreamy-squishing-goose"
R="/tmp/claude-1000/s/742011018367/scratchpad/rr"
shutil.rmtree(R, ignore_errors=True); os.makedirs(R)
env=dict(os.environ, GIT_AUTHOR_NAME="a",GIT_AUTHOR_EMAIL="a@b",GIT_COMMITTER_NAME="a",GIT_COMMITTER_EMAIL="a@b")
def g(*a, inp=None):
    return subprocess.run(["git",*a],cwd=R,env=env,capture_output=True,text=True,input=inp).stdout.strip()
def flt(names):
    return subprocess.run(["python3","-I",W+"/scripts/ci_changed_paths.py"],input=names,capture_output=True,text=True).stdout.strip()
g("init","-q","."); os.makedirs(R+"/docs/appstore"); open(R+"/docs/appstore/de.md","w").write("hallo\n")
g("add","-A"); A=g("commit-tree",g("write-tree"),"-m","a")
os.makedirs(R+"/docs/x"); g("mv","docs/appstore/de.md","docs/x/de.md"); B=g("commit-tree",g("write-tree"),"-p",A,"-m","b")
for label,args in [("OHNE --no-renames",["diff","--name-only"]),("MIT --no-renames (CI)",["diff","--no-renames","--name-only"])]:
    out=g("-c","core.quotePath=false",*args,A+".."+B); print(label,repr(out),"->",flt(out))
os.makedirs(R+"/docs/appstore/é"); open(R+"/docs/appstore/é/f.md","w").write("x")
g("add","-A"); C=g("commit-tree",g("write-tree"),"-p",B,"-m","c")
for label,args in [("é quotePath=false",["-c","core.quotePath=false","diff","--no-renames","--name-only"]),("é default quoting",["diff","--no-renames","--name-only"])]:
    out=g(*args,B+".."+C); print(label,repr(out),"->",flt(out))
