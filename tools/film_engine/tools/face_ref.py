"""finished pictures of the film's face shot, to compare with.  face_ref.py frame ...  -> ref/face/0123.png (1920 x 806)"""
import sys; S=os.environ["FILM_WORK"]; sys.path.insert(0,S+"/tz/src")
import post, os
for f in sys.argv[1:]: print(post.one((S+"/tz/fin19",S+"/gm/ref/face",int(f),1920,806)),flush=True)
