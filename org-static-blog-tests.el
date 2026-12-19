;;; org-static-blog-tests.el --- Tests for org-static-blog -*- lexical-binding: t; -*-

;;; Commentary:
;; Unit and integration tests for `org-static-blog', verifying preview tag
;; rendering in <header> with <h1> titles, absence of duplicate <footer> tag
;; lists, archive tags, Atom 1.0 feed generation, tag page assembly,
;; relative directory resolution, static asset copying, and empty post checks.

;;; Code:

(require 'ert)
(require 'org-static-blog)

(defmacro org-static-blog-test--with-temp-blog (&rest body)
  "Set up an isolated temporary blog directory structure and evaluate BODY."
  (declare (indent 0))
  `(let* ((root-dir (file-name-as-directory
                     (make-temp-file "org-static-blog-test-" t)))
          (default-directory root-dir)
          (posts-dir (file-name-concat root-dir "posts"))
          (drafts-dir (file-name-concat root-dir "drafts"))
          (publish-dir (file-name-concat root-dir "public"))
          (static-dir (file-name-concat root-dir "static"))
          (org-static-blog-publish-url "https://example.com")
          (org-static-blog-publish-title "Test Blog")
          (org-static-blog-publish-directory "public")
          (org-static-blog-posts-directory "posts")
          (org-static-blog-drafts-directory "drafts")
          (org-static-blog-static-directory "static")
          (org-static-blog-tags-file "tags.html")
          (org-static-blog-archive-file "archive.html")
          (org-static-blog-enable-tags t)
          (org-static-blog-use-preview t)
          (org-static-blog-preview-date-first-p nil)
          (org-static-blog-preview-link-p nil)
          (org-static-blog-preview-ellipsis "(...)")
          (org-static-blog-atom-author nil)
          (org-static-blog-atom-logo nil)
          (org-static-blog-atom-icon nil)
          (org-static-blog-atom-excluded-tag "private")
          (org-static-blog-atom-max-entries nil)
          (org-static-blog-atom-extra "")
          (org-static-blog-enable-tag-atom nil)
          (org-static-blog-no-comments-tag "nocomments"))
     (make-directory posts-dir t)
     (make-directory drafts-dir t)
     (make-directory publish-dir t)
     (make-directory static-dir t)
     (unwind-protect
         (progn ,@body)
       (delete-directory root-dir t))))

(defun org-static-blog-test--write-post (dir filename content)
  "Write CONTENT to FILENAME inside DIR and return full path."
  (let ((path (file-name-concat dir filename)))
    (make-directory (file-name-directory path) t)
    (with-temp-file path
      (insert content))
    path))

(defun org-static-blog-test--url (path)
  "Build full test URL for PATH."
  (file-name-concat org-static-blog-publish-url path))

(defun org-static-blog-test--read-file (path)
  "Return contents of PATH as a string."
  (with-temp-buffer
    (insert-file-contents path)
    (buffer-string)))

(ert-deftest org-static-blog-test-preview-tags-in-header-only ()
  "Verify preview renders <h1> title and tags inside <header> and omits <footer>."
  (org-static-blog-test--with-temp-blog
    (let ((post (org-static-blog-test--write-post
                 posts-dir "2026-01-15-sample.org"
                 (concat "#+title: Sample Preview Post\n"
                         "#+date: <2026-01-15 10:00>\n"
                         "#+filetags: :emacs:orgmode:private:nocomments:\n\n"
                         "First paragraph for preview.\n\n"
                         "Second paragraph hidden in preview.\n"))))
      (org-static-blog-publish-file post)
      (let ((preview (org-static-blog-get-preview post)))
        (should (string-match-p "<header>\n<div class=\"headline\">" preview))
        (should (string-match-p
                 (regexp-quote
                  (format "<h1 class=\"post-title preview-title\"><a href=\"%s\">Sample Preview Post</a></h1>"
                          (org-static-blog-test--url "2026-01-15-sample.html")))
                 preview))
        (should (string-match-p
                 (regexp-quote
                  (format "<div class=\"taglist\">:<a href=\"%s\">emacs</a>:<a href=\"%s\">orgmode</a>:</div>"
                          (org-static-blog-test--url "tag-emacs.html")
                          (org-static-blog-test--url "tag-orgmode.html")))
                 preview))
        (should-not (string-match-p "tag-private\\.html" preview))
        (should-not (string-match-p "tag-nocomments\\.html" preview))
        (should-not (string-match-p "<footer>" preview))
        (should-not (string-match-p "</footer>" preview))
        (should (string-match-p "<p>\n[ \t]*First paragraph for preview\\.\n[ \t]*</p>" preview))
        (should (string-match-p (regexp-quote "(...)") preview))))))

(ert-deftest org-static-blog-test-preview-date-first-layout ()
  "Verify `org-static-blog-preview-date-first-p' places date before headline in <header>."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-preview-date-first-p t)
          (post (org-static-blog-test--write-post
                 posts-dir "2026-02-10-date-first.org"
                 (concat "#+title: Date First Post\n"
                         "#+date: <2026-02-10 12:00>\n"
                         "#+filetags: :lisp:\n\n"
                         "Only paragraph.\n"))))
      (org-static-blog-publish-file post)
      (let ((preview (org-static-blog-get-preview post)))
        (should (string-match-p
                 "<header>\n<div class=\"post-date\">[^<]+</div>\n<div class=\"headline\"><h1 class=\"post-title preview-title\">"
                 preview))
        (should (string-match-p
                 (regexp-quote
                  (format "<div class=\"taglist\">:<a href=\"%s\">lisp</a>:</div>"
                          (org-static-blog-test--url "tag-lisp.html")))
                 preview))
        (should-not (string-match-p "<footer>" preview))))))

(ert-deftest org-static-blog-test-preview-tags-disabled ()
  "Verify preview renders empty colon taglist in <header> when tags are disabled."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-enable-tags nil)
          (post (org-static-blog-test--write-post
                 posts-dir "2026-03-05-no-tags.org"
                 (concat "#+title: Untagged Preview\n"
                         "#+date: <2026-03-05 09:00>\n"
                         "#+filetags: :emacs:\n\n"
                         "Summary paragraph.\n"))))
      (org-static-blog-publish-file post)
      (let ((preview (org-static-blog-get-preview post)))
        (should (string-match-p "<div class=\"taglist\">:</div>" preview))
        (should-not (string-match-p "tag-emacs\\.html" preview))
        (should-not (string-match-p "<footer>" preview))))))

(ert-deftest org-static-blog-test-full-publish-index-uses-preview-header-tags ()
  "Verify `org-static-blog-publish' writes index.html with <h1> header tags and no article footer."
  (org-static-blog-test--with-temp-blog
    (org-static-blog-test--write-post
     posts-dir "2026-04-01-index-test.org"
     (concat "#+title: Index Integration Test\n"
             "#+date: <2026-04-01 08:30>\n"
             "#+filetags: :blogging:\n\n"
             "Intro text.\n\n"
             "More text.\n"))
    (org-static-blog-publish t)
    (let* ((index-path (file-name-concat publish-dir "index.html"))
           (index-html (org-static-blog-test--read-file index-path)))
      (should (file-exists-p index-path))
      (should (string-match "<main>\\(\\(?:.\\|\n\\)*?\\)</main>" index-html))
      (let ((main-content (match-string 1 index-html)))
        (should (string-match-p "<h1 class=\"post-title preview-title\">" main-content))
        (should (string-match-p
                 (regexp-quote
                  (format "<div class=\"taglist\">:<a href=\"%s\">blogging</a>:</div>"
                          (org-static-blog-test--url "tag-blogging.html")))
                 main-content))
        (should-not (string-match-p "<footer>" main-content))))))

(ert-deftest org-static-blog-test-index-without-preview-omits-footer-tags ()
  "Verify `index.html' with `org-static-blog-use-preview' nil keeps tags in <header> and omits <footer>."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-use-preview nil))
      (org-static-blog-test--write-post
       posts-dir "2026-04-05-full-index.org"
       (concat "#+title: Full Index Post\n"
               "#+date: <2026-04-05 09:00>\n"
               "#+filetags: :emacs:\n\n"
               "First paragraph.\n\n"
               "Second paragraph.\n"))
      (org-static-blog-publish t)
      (let* ((index-path (file-name-concat publish-dir "index.html"))
             (index-html (org-static-blog-test--read-file index-path)))
        (should (string-match "<main>\\(\\(?:.\\|\n\\)*?\\)</main>" index-html))
        (let ((main-content (match-string 1 index-html)))
          (should (string-match-p "Second paragraph\\." main-content))
          (should (string-match-p
                   (regexp-quote
                    (format "<div class=\"taglist\">:<a href=\"%s\">emacs</a>:</div>"
                            (org-static-blog-test--url "tag-emacs.html")))
                   main-content))
          (should-not (string-match-p "<footer>" main-content)))))))

(ert-deftest org-static-blog-test-atom-basic-and-exclusions ()
  "Verify Atom generation includes full post content, categories, and excludes private/draft posts."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-atom-extra "  <subtitle>Custom Subtitle</subtitle>\n"))
      (org-static-blog-test--write-post
       posts-dir "2026-05-01-older.org"
       (concat "#+title: Older Atom Post\n"
               "#+date: <2026-05-01 09:00>\n"
               "#+filetags: :emacs:\n\n"
               "Older first paragraph.\n\n"
               "Older second paragraph.\n"))
      (org-static-blog-test--write-post
       posts-dir "2026-05-10-newer.org"
       (concat "#+title: Newer Atom Post\n"
               "#+date: <2026-05-10 14:30>\n"
               "#+filetags: :emacs:orgmode:\n\n"
               "Newer first paragraph.\n\n"
               "Newer second paragraph.\n"))
      (org-static-blog-test--write-post
       posts-dir "2026-05-12-secret.org"
       (concat "#+title: Secret Post\n"
               "#+date: <2026-05-12 10:00>\n"
               "#+filetags: :private:\n\n"
               "Secret content.\n"))
      (org-static-blog-test--write-post
       drafts-dir "2026-05-15-draft.org"
       (concat "#+title: Draft Post\n"
               "#+date: <2026-05-15 10:00>\n"
               "#+filetags: :emacs:\n\n"
               "Draft content.\n"))
      (org-static-blog-publish t)
      (let* ((atom-path (file-name-concat publish-dir "atom.xml"))
             (atom-xml (org-static-blog-test--read-file atom-path)))
        (should (file-exists-p atom-path))
        (should (string-match-p "<title><!\\[CDATA\\[Test Blog\\]\\]></title>" atom-xml))
        (should (string-match-p "<subtitle>Custom Subtitle</subtitle>" atom-xml))
        (let ((pos-newer (string-match "Newer Atom Post" atom-xml))
              (pos-older (string-match "Older Atom Post" atom-xml)))
          (should pos-newer)
          (should pos-older)
          (should (< pos-newer pos-older)))
        (should (string-match-p "Newer first paragraph\\." atom-xml))
        (should (string-match-p "Newer second paragraph\\." atom-xml))
        (should (string-match-p "<category term=\"emacs\"/>" atom-xml))
        (should (string-match-p "<category term=\"orgmode\"/>" atom-xml))
        (should (string-match-p
                 (regexp-quote
                  (format "<link rel=\"alternate\" type=\"text/html\" href=\"%s\"/>"
                          (org-static-blog-test--url "2026-05-10-newer.html")))
                 atom-xml))
        (should-not (string-match-p "Secret Post" atom-xml))
        (should-not (string-match-p "Draft Post" atom-xml))))))

(ert-deftest org-static-blog-test-atom-max-entries-and-tag-feeds ()
  "Verify `org-static-blog-atom-max-entries' and `org-static-blog-enable-tag-atom'."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-atom-max-entries 2)
          (org-static-blog-enable-tag-atom t))
      (org-static-blog-test--write-post
       posts-dir "2026-06-01-first.org"
       (concat "#+title: First Post\n"
               "#+date: <2026-06-01 08:00>\n"
               "#+filetags: :lisp:\n\n"
               "First body.\n"))
      (org-static-blog-test--write-post
       posts-dir "2026-06-02-second.org"
       (concat "#+title: Second Post\n"
               "#+date: <2026-06-02 08:00>\n"
               "#+filetags: :lisp:elisp:\n\n"
               "Second body.\n"))
      (org-static-blog-test--write-post
       posts-dir "2026-06-03-third.org"
       (concat "#+title: Third Post\n"
               "#+date: <2026-06-03 08:00>\n"
               "#+filetags: :lisp:\n\n"
               "Third body.\n"))
      (org-static-blog-publish t)
      (let ((main-atom (org-static-blog-test--read-file
                        (file-name-concat publish-dir "atom.xml")))
            (lisp-atom-path (file-name-concat publish-dir "lisp-atom.xml"))
            (elisp-atom-path (file-name-concat publish-dir "elisp-atom.xml")))
        (should (string-match-p "Third Post" main-atom))
        (should (string-match-p "Second Post" main-atom))
        (should-not (string-match-p "First Post" main-atom))
        (should (file-exists-p lisp-atom-path))
        (should (file-exists-p elisp-atom-path))
        (let ((lisp-atom (org-static-blog-test--read-file lisp-atom-path))
              (elisp-atom (org-static-blog-test--read-file elisp-atom-path)))
          (should (string-match-p "<title><!\\[CDATA\\[Test Blog - lisp\\]\\]></title>" lisp-atom))
          (should (string-match-p "Third Post" lisp-atom))
          (should (string-match-p "Second Post" lisp-atom))
          (should-not (string-match-p "First Post" lisp-atom))
          (should (string-match-p "Second Post" elisp-atom))
          (should-not (string-match-p "Third Post" elisp-atom)))))))

(ert-deftest org-static-blog-test-tags-archive-and-per-tag-pages ()
  "Verify `tags.html' and `tag-<name>.html' generation, ordering, and preview layout."
  (org-static-blog-test--with-temp-blog
    (org-static-blog-test--write-post
     posts-dir "2026-07-01-alpha.org"
     (concat "#+title: Alpha Emacs Post\n"
             "#+date: <2026-07-01 09:00>\n"
             "#+filetags: :Emacs:private:\n\n"
             "Alpha preview paragraph.\n\n"
             "Alpha hidden body.\n"))
    (org-static-blog-test--write-post
     posts-dir "2026-07-10-beta.org"
     (concat "#+title: Beta Emacs and Lisp Post\n"
             "#+date: <2026-07-10 11:00>\n"
             "#+filetags: :emacs:lisp:\n\n"
             "Beta preview paragraph.\n\n"
             "Beta hidden body.\n"))
    (org-static-blog-test--write-post
     posts-dir "2026-07-15-secret-only.org"
     (concat "#+title: Secret Only Post\n"
             "#+date: <2026-07-15 12:00>\n"
             "#+filetags: :private:\n\n"
             "Secret text.\n"))
    (org-static-blog-publish t)

    (let* ((tags-path (file-name-concat publish-dir "tags.html"))
           (tags-html (org-static-blog-test--read-file tags-path)))
      (should (file-exists-p tags-path))
      (should (string-match-p "<h1 class=\"title\">Tags</h1>" tags-html))
      (let ((pos-emacs (string-match "<h1 class=\"tags-title\">Posts tagged \"emacs\":</h1>" tags-html))
            (pos-lisp (string-match "<h1 class=\"tags-title\">Posts tagged \"lisp\":</h1>" tags-html)))
        (should pos-emacs)
        (should pos-lisp)
        (should (< pos-emacs pos-lisp)))
      (let ((pos-alpha (string-match "Alpha Emacs Post" tags-html))
            (pos-beta (string-match "Beta Emacs and Lisp Post" tags-html)))
        (should pos-alpha)
        (should pos-beta)
        (should (< pos-alpha pos-beta)))
      (should-not (string-match-p "Posts tagged \"private\"" tags-html))
      (should-not (string-match-p "Secret Only Post" tags-html)))

    (let* ((tag-emacs-path (file-name-concat publish-dir "tag-emacs.html"))
           (tag-emacs-html (org-static-blog-test--read-file tag-emacs-path)))
      (should (file-exists-p tag-emacs-path))
      (should-not (file-exists-p (file-name-concat publish-dir "tag-private.html")))
      (should (string-match "<main>\\(\\(?:.\\|\n\\)*?\\)</main>" tag-emacs-html))
      (let ((main-content (match-string 1 tag-emacs-html)))
        (should (string-match-p "<h1 class=\"title\">Posts tagged \"Emacs\":</h1>" main-content))
        (let ((pos-beta (string-match "Beta Emacs and Lisp Post" main-content))
              (pos-alpha (string-match "Alpha Emacs Post" main-content)))
          (should pos-beta)
          (should pos-alpha)
          (should (< pos-beta pos-alpha)))
        (should (string-match-p
                 (regexp-quote
                  (format "<div class=\"taglist\">:<a href=\"%s\">emacs</a>:<a href=\"%s\">lisp</a>:</div>"
                          (org-static-blog-test--url "tag-emacs.html")
                          (org-static-blog-test--url "tag-lisp.html")))
                 main-content))
        (should-not (string-match-p "<footer>" main-content))
        (should-not (string-match-p "Alpha hidden body\\." main-content))
        (should-not (string-match-p "Beta hidden body\\." main-content))))

    (let* ((tag-lisp-path (file-name-concat publish-dir "tag-lisp.html"))
           (tag-lisp-html (org-static-blog-test--read-file tag-lisp-path)))
      (should (file-exists-p tag-lisp-path))
      (should (string-match-p "Beta Emacs and Lisp Post" tag-lisp-html))
      (should-not (string-match-p "Alpha Emacs Post" tag-lisp-html)))))

(ert-deftest org-static-blog-test-tags-disabled-skips-tag-pages ()
  "Verify `org-static-blog-publish' does not generate `tags.html' or `tag-*.html' when tags are disabled."
  (org-static-blog-test--with-temp-blog
    (let ((org-static-blog-enable-tags nil))
      (org-static-blog-test--write-post
       posts-dir "2026-08-01-post.org"
       (concat "#+title: Post Without Tag Pages\n"
               "#+date: <2026-08-01 10:00>\n"
               "#+filetags: :emacs:\n\n"
               "Body text.\n"))
      (org-static-blog-publish t)
      (should-not (file-exists-p (file-name-concat publish-dir "tags.html")))
      (should-not (file-exists-p (file-name-concat publish-dir "tag-emacs.html"))))))

(ert-deftest org-static-blog-test-archive-includes-post-tags ()
  "Verify `archive.html' renders post tags inside each article's <header>."
  (org-static-blog-test--with-temp-blog
    (org-static-blog-test--write-post
     posts-dir "2026-09-01-archive-post.org"
     (concat "#+title: Archive Tagged Post\n"
             "#+date: <2026-09-01 10:00>\n"
             "#+filetags: :emacs:archive-tag:private:\n\n"
             "Body text.\n"))
    (org-static-blog-publish t)
    (let* ((archive-path (file-name-concat publish-dir "archive.html"))
           (archive-html (org-static-blog-test--read-file archive-path)))
      (should (file-exists-p archive-path))
      (should (string-match "<main>\\(\\(?:.\\|\n\\)*?\\)</main>" archive-html))
      (let ((main-content (match-string 1 archive-html)))
        (should (string-match-p
                 (regexp-quote
                  (format "<div class=\"taglist\">:<a href=\"%s\">emacs</a>:<a href=\"%s\">archive-tag</a>:</div>"
                          (org-static-blog-test--url "tag-emacs.html")
                          (org-static-blog-test--url "tag-archive-tag.html")))
                 main-content))
        (should-not (string-match-p "tag-private\\.html" main-content))
        (should-not (string-match-p "<footer>" main-content))))))

(ert-deftest org-static-blog-test-static-files-copied-only-when-newer ()
  "Verify static files resolve relative to blog root and copy only when newer."
  (org-static-blog-test--with-temp-blog
    (org-static-blog-test--write-post
     posts-dir "2026-10-01-static-test.org"
     (concat "#+title: Static Test Post\n"
             "#+date: <2026-10-01 10:00>\n\n"
             "Body text.\n"))
    (let ((src-css (org-static-blog-test--write-post
                    static-dir "style.css" "body { color: black; }\n"))
          (src-nested (org-static-blog-test--write-post
                       (file-name-concat static-dir "img") "logo.svg" "<svg/>\n"))
          (dest-css (file-name-concat publish-dir "static" "style.css"))
          (dest-nested (file-name-concat publish-dir "static" "img" "logo.svg")))
      (org-static-blog-publish t)
      (should (file-exists-p dest-css))
      (should (file-exists-p dest-nested))
      (should (string-equal (org-static-blog-test--read-file dest-css)
                            "body { color: black; }\n"))
      ;; Make destination newer than source and verify older source does not overwrite
      (with-temp-file dest-css
        (insert "body { color: red; }\n"))
      (set-file-times src-css (time-subtract (current-time) 120))
      (set-file-times dest-css (time-add (current-time) 120))
      (org-static-blog-publish t)
      (should (string-equal (org-static-blog-test--read-file dest-css)
                            "body { color: red; }\n"))
      ;; Make source newer than destination and verify it updates
      (with-temp-file src-css
        (insert "body { color: blue; }\n"))
      (set-file-times src-css (time-add (current-time) 240))
      (org-static-blog-publish t)
      (should (string-equal (org-static-blog-test--read-file dest-css)
                            "body { color: blue; }\n")))))

(ert-deftest org-static-blog-test-creates-missing-dirs-and-fails-when-posts-empty ()
  "Verify `org-static-blog-publish' creates missing directories and errors if posts directory has no posts."
  (org-static-blog-test--with-temp-blog
    (delete-directory posts-dir t)
    (delete-directory drafts-dir t)
    (delete-directory static-dir t)
    (delete-directory publish-dir t)
    (should-error (org-static-blog-publish t) :type 'user-error)
    (should (file-directory-p posts-dir))
    (should (file-directory-p drafts-dir))
    (should (file-directory-p static-dir))
    (should (file-directory-p publish-dir))))

(provide 'org-static-blog-tests)

;;; org-static-blog-tests.el ends here
