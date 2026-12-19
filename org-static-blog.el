;;; org-static-blog.el --- Simple org-mode based static blog generator  -*- lexical-binding: t; -*-

;; Author:  Ilia Mankaev
;; URL: https://github.com
;; Package-Version: 1.8.0
;; Package-Requires: ((emacs "31.1"))
;; Keywords: outlines, hypermedia, wp

;;; Commentary:

;; Static blog generators are a dime a dozen.  This is one more, which
;; focuses on being simple.  All files are simple `org-mode' files in a
;; directory.  The only requirement is that every Org file must have a
;; #+TITLE and a #+DATE, and optionally, #+FILETAGS.

;; Set up your blog by customizing `org-static-blog' parameters, then
;; call `M-x org-static-blog-publish' to render the whole blog or
;; `M-x org-static-blog-publish-file' to render only a single file.

;; Above all, I tried to make `org-static-blog' as simple as possible.
;; There are no magic tricks, and all of the source code is meant to
;; be easy to read, understand and modify.

;; If you have questions, if you find bugs, or if you would like to
;; contribute something to `org-static-blog', please open an issue or
;; pull request on GitHub.

;; Finally, I would like to remind you that I am developing this
;; project for free, and in my spare time.  While I try to be as
;; accommodating as possible, I cannot guarantee a timely response to
;; issues.  Publishing Open Source Software on GitHub does not imply an
;; obligation to *fix your problem right now*.  Please be civil.

;;; Code:

(require 'autoinsert)
(require 'org)
(require 'ox-html)
(require 'mailcap)

(defgroup org-static-blog nil
  "Settings for a static blog generator using `org-mode'."
  :version "1.8.0"
  :group 'applications)

(defcustom org-static-blog-publish-url "https://example.com"
  "URL of the blog."
  :type 'string
  :safe t)

(defcustom org-static-blog-publish-title "Example.com"
  "Title of the blog."
  :type 'string
  :safe t)

(defcustom org-static-blog-publish-directory "public"
  "Directory where published HTML files are stored.
If relative, it is resolved relative to the blog root (`default-directory')."
  :type 'directory)

(defcustom org-static-blog-posts-directory "posts"
  "Directory where published Org files are stored.
If relative, it is resolved relative to the blog root (`default-directory').
When publishing, posts are rendered as HTML, and included in the
index, archive, tags, and Atom feed."
  :type 'directory)

(defcustom org-static-blog-drafts-directory "drafts"
  "Directory where unpublished Org files are stored.
If relative, it is resolved relative to the blog root (`default-directory').
When publishing, drafts are rendered as HTML, but not included in
the index, archive, tags, or Atom feed."
  :type 'directory)

(defcustom org-static-blog-static-directory "static"
  "Directory containing static assets to copy into `static/' in the publish directory.
If relative, it is resolved relative to the blog root (`default-directory')."
  :type 'directory)

(defcustom org-static-blog-index-file "index.html"
  "File name of the blog landing page.
The index page contains the most recent
`org-static-blog-index-length' full-text posts."
  :type 'string
  :safe t)

(defcustom org-static-blog-index-length 5
  "Number of articles to include on index page."
  :type 'integer
  :safe t)

(defcustom org-static-blog-archive-file "archive.html"
  "File name of the list of all blog posts.
The archive page lists all posts as headlines."
  :type 'string
  :safe t)

(defcustom org-static-blog-tags-file "tags.html"
  "File name of the list of all blog posts by tag.
The tags page lists all posts as headlines."
  :type 'string
  :safe t)

(defcustom org-static-blog-enable-tags nil
  "Show tags below posts, and generate tag pages."
  :group 'org-static-blog
  :type 'boolean
  :safe t)

(defcustom org-static-blog-enable-deprecation-warning t
  "Show deprecation warnings."
  :type 'boolean)

(defcustom org-static-blog-atom-author nil
  "Author name for the Atom 1.0 feed <author><name> element.
Defaults to `org-static-blog-publish-title' when nil or empty so
that generated feeds pass strict Atom 1.0 validation."
  :type '(choice (const :tag "Use blog title" nil)
                 (string :tag "Author name"))
  :safe t)

(defcustom org-static-blog-atom-logo nil
  "Relative URL of the Atom feed <logo> image (2:1 aspect ratio recommended).
Falls back to `org-static-blog-image' when nil or empty."
  :type '(choice (const :tag "Fallback to `org-static-blog-image'" nil)
                 (string :tag "Relative image URL"))
  :safe t)

(defcustom org-static-blog-atom-icon nil
  "Relative URL of the Atom feed <icon> image (1:1 square aspect ratio recommended)."
  :type '(choice (const :tag "None" nil)
                 (string :tag "Relative image URL"))
  :safe t)

(defcustom org-static-blog-atom-excluded-tag nil
  "Posts with this tag won't be included in the Atom feeds."
  :type '(choice (const :tag "None" nil)
                 (string :tag "Tag name"))
  :safe t)

(defcustom org-static-blog-no-comments-tag nil
  "Posts with this tag won't include comments."
  :type '(choice (const :tag "None" nil)
                 (string :tag "Tag name"))
  :safe t)

(defcustom org-static-blog-atom-extra ""
  "Extra XML information for the Atom feed header.
This information is placed right before the sequence of entries.
You can add custom metadata for the feed, or advertise that you built
your blog with Emacs, `org-mode' and `org-static-blog'."
  :type 'string
  :safe t)

(defcustom org-static-blog-atom-max-entries nil
  "Maximum number of entries in the Atom feed.
If nil (the default), all existing posts are included."
  :type '(choice (const nil) integer)
  :safe t)

(defcustom org-static-blog-enable-tag-atom nil
  "Whether to generate per-tag Atom feeds.

When this flag is set, an Atom file with name `<tag>-atom.xml' is
created for each existing tag.  The options `org-static-blog-atom-extra',
`org-static-blog-atom-max-entries' and `org-static-blog-atom-excluded-tag'
are also used to construct per-tag Atom feeds."
  :type 'boolean)

(defcustom org-static-blog-page-header ""
  "HTML to put in the <head> of each page."
  :type 'string
  :safe t)

(defcustom org-static-blog-page-preamble ""
  "HTML to put in the <header> of each page."
  :type 'string
  :safe t)

(defcustom org-static-blog-page-postamble ""
  "HTML to put in the <footer> of each page."
  :type 'string
  :safe t)

(defcustom org-static-blog-index-front-matter ""
  "HTML to put at the beginning of the index page."
  :type 'string
  :safe t)

(defcustom org-static-blog-post-preamble-text ""
  "HTML to put before every post."
  :type 'string
  :safe t)

(defcustom org-static-blog-post-postamble-text ""
  "HTML to put after every post."
  :type 'string
  :safe t)

(defcustom org-static-blog-post-comments ""
  "HTML code for comments to put after each blog post."
  :type 'string
  :safe t)

(defcustom org-static-blog-langcode "en"
  "Language code for the blog content."
  :type 'string
  :safe t)

(defcustom org-static-blog-use-preview nil
  "Use preview versions of posts on multipost pages.

See also `org-static-blog-preview-start',
`org-static-blog-preview-end', `org-static-blog-preview-ellipsis'
and `org-static-blog-preview-link-p'."
  :type 'boolean
  :safe t)

(defcustom org-static-blog-preview-start nil
  "Marker indicating the beginning of a post's preview.

When set to nil, look for the first occurrence of <p> in the
generated HTML.  See also `org-static-blog-preview-end'."
  :type '(choice (const :tag "First paragraph" nil) (string))
  :safe t)

(defcustom org-static-blog-preview-end nil
  "Marker indicating the end of a post's preview.

When set to nil, look for the first occurrence of </p> after
`org-static-blog-preview-start' (or the first <p> if that is nil)
in the generated HTML."
  :type '(choice (const :tag "First paragraph" nil) (string))
  :safe t)

(defcustom org-static-blog-preview-convert-titles t
  "When preview is enabled, convert <h1> to <h2> for the previews."
  :type 'boolean
  :safe t)

(defcustom org-static-blog-preview-ellipsis "(...)"
  "The HTML appended to the preview if some part of the post is hidden.

The contents shown in the preview is determined by the values of
the variables `org-static-blog-preview-start' and
`org-static-blog-preview-end'."
  :type 'string
  :safe t)

(defcustom org-static-blog-no-post-tag "nonpost"
  "Do not publish the subtree with this tag or property."
  :type 'string
  :safe t)

(defcustom org-static-blog-preview-link-p nil
  "Whether to make the preview ellipsis a link to the article's page."
  :type 'boolean
  :safe t)

(defcustom org-static-blog-preview-date-first-p nil
  "If non-nil, print post dates before title in the preview view."
  :type 'boolean
  :safe t)

(defcustom org-static-blog-suggested-filename-cleaning-regexp "\\s-"
  "Regexp used to clean the suggested filename."
  :type 'string
  :safe t)

(defcustom org-static-blog-enable-og-tags nil
  "Whether to generate Open Graph Protocol meta tags."
  :group 'org-static-blog
  :type 'boolean
  :safe t)

(defcustom org-static-blog-image ""
  "Default image relative URL to be used as Open Graph image and Atom feed logo.

Used for Open Graph tags when enabled, and as a fallback for
`org-static-blog-atom-logo' in Atom feeds.  It can be overridden per
post with the `#+image' property."
  :type 'string
  :safe t)

;; Localization support
(defconst org-static-blog-texts
  '((other-posts
     ("en" . "Other posts")
     ("pl" . "Pozostałe wpisy")
     ("ru" . "Другие публикации")
     ("by" . "Іншыя публікацыі")
     ("it" . "Altri articoli")
     ("es" . "Otros artículos")
     ("fr" . "Autres articles")
     ("zh" . "其他帖子")
     ("ja" . "他の投稿"))
    (date-format
     ("en" . "%d %b %Y")
     ("pl" . "%Y-%m-%d")
     ("ru" . "%d.%m.%Y")
     ("by" . "%d.%m.%Y")
     ("it" . "%d/%m/%Y")
     ("es" . "%d/%m/%Y")
     ("fr" . "%d-%m-%Y")
     ("zh" . "%Y-%m-%d")
     ("ja" . "%Y/%m/%d"))
    (tags
     ("en" . "Tags")
     ("pl" . "Tagi")
     ("ru" . "Ярлыки")
     ("by" . "Ярлыкі")
     ("it" . "Categorie")
     ("es" . "Categoría")
     ("fr" . "Tags")
     ("zh" . "标签")
     ("ja" . "タグ"))
    (archive
     ("en" . "Archive")
     ("pl" . "Archiwum")
     ("ru" . "Архив")
     ("by" . "Архіў")
     ("it" . "Archivio")
     ("es" . "Archivo")
     ("fr" . "Archive")
     ("zh" . "归档")
     ("ja" . "アーカイブ"))
    (posts-tagged
     ("en" . "Posts tagged")
     ("pl" . "Wpisy z tagiem")
     ("ru" . "Публикации с ярлыками")
     ("by" . "Публікацыі")
     ("it" . "Articoli nella categoria")
     ("es" . "Artículos de la categoría")
     ("fr" . "Articles tagués")
     ("zh" . "打标签的帖子")
     ("ja" . "タグ付けされた投稿"))
    (no-prev-post
     ("en" . "There is no previous post")
     ("pl" . "Poprzedni wpis nie istnieje")
     ("ru" . "Нет предыдущей публикации")
     ("by" . "Няма папярэдняй публікацыі")
     ("it" . "Non c'è nessun articolo precedente")
     ("es" . "No existe un artículo precedente")
     ("fr" . "Il n'y a pas d'article précédent")
     ("zh" . "无更旧的帖子")
     ("ja" . "前の投稿はありません"))
    (no-next-post
     ("en" . "There is no next post")
     ("pl" . "Następny wpis nie istnieje")
     ("ru" . "Нет следующей публикации")
     ("by" . "Няма наступнай публікацыі")
     ("it" . "Non c'è nessun articolo successivo")
     ("es" . "No hay artículo siguiente")
     ("fr" . "Il n'y a pas d'article suivants")
     ("zh" . "无更新的帖子")
     ("ja" . "次の投稿はありません"))
    (title
     ("en" . "Title: ")
     ("pl" . "Tytuł: ")
     ("ru" . "Заголовок: ")
     ("by" . "Загаловак: ")
     ("it" . "Titolo: ")
     ("es" . "Título: ")
     ("fr" . "Titre : ")
     ("zh" . "标题：")
     ("ja" . "タイトル: "))
    (filename
     ("en" . "Filename: ")
     ("pl" . "Nazwa pliku: ")
     ("ru" . "Имя файла: ")
     ("by" . "Імя файла: ")
     ("it" . "Nome del file: ")
     ("es" . "Nombre del archivo: ")
     ("fr" . "Nom du fichier :")
     ("zh" . "文件名：")
     ("ja" . "ファイル名: ")))
  "Localized UI strings keyed by identifier and language code.")

(defsubst org-static-blog--concat-to-dir (dir filename)
  "Concatenate FILENAME to DIR interpreted as a directory."
  (file-name-concat dir filename))

(define-obsolete-function-alias 'concat-to-dir
  #'org-static-blog--concat-to-dir "1.8.0")

(defun org-static-blog--root-directory ()
  "Return the blog root directory as an expanded directory path."
  (file-name-as-directory
   (expand-file-name (or default-directory "~"))))

(defun org-static-blog--resolve-publish-directory ()
  "Return the expanded path for `org-static-blog-publish-directory'."
  (file-name-as-directory
   (expand-file-name org-static-blog-publish-directory
                     (org-static-blog--root-directory))))

(defun org-static-blog--resolve-posts-directory ()
  "Return the expanded path for `org-static-blog-posts-directory'."
  (file-name-as-directory
   (expand-file-name org-static-blog-posts-directory
                     (org-static-blog--root-directory))))

(defun org-static-blog--resolve-drafts-directory ()
  "Return the expanded path for `org-static-blog-drafts-directory'."
  (file-name-as-directory
   (expand-file-name org-static-blog-drafts-directory
                     (org-static-blog--root-directory))))

(defun org-static-blog--resolve-static-directory ()
  "Return the expanded path for `org-static-blog-static-directory'.
Relative paths are resolved relative to the blog root (`default-directory')."
  (file-name-as-directory
   (expand-file-name org-static-blog-static-directory
                     (org-static-blog--root-directory))))

(defun org-static-blog--copy-static-files ()
  "Copy newer files from `org-static-blog-static-directory' into `static/' inside the publish directory."
  (let* ((src-dir (org-static-blog--resolve-static-directory))
         (dest-dir (file-name-as-directory
                    (file-name-concat (org-static-blog--resolve-publish-directory)
                                      "static"))))
    (make-directory dest-dir t)
    (when (file-directory-p src-dir)
      (dolist (src-file (directory-files-recursively src-dir ".*"))
        (let* ((rel-path (file-relative-name src-file src-dir))
               (dest-file (file-name-concat dest-dir rel-path)))
          (when (or (not (file-exists-p dest-file))
                    (file-newer-than-file-p src-file dest-file))
            (make-directory (file-name-directory dest-file) t)
            (copy-file src-file dest-file t t)))))))

(defun org-static-blog--escape-attr (str)
  "Escape double quotes and special XML/HTML characters in STR for attributes."
  (when str
    (xml-escape-string str)))

(defun org-static-blog--image-mime-type (url-or-path)
  "Infer the MIME type string for an image URL-OR-PATH from its file extension."
  (when (and url-or-path (not (string-empty-p url-or-path)))
    (let* ((clean-path (car (split-string url-or-path "[?#]")))
           (ext (file-name-extension clean-path)))
      (when ext
        (pcase (downcase ext)
          ((or "jpg" "jpeg") "image/jpeg")
          ("png" "image/png")
          ("gif" "image/gif")
          ("webp" "image/webp")
          ("avif" "image/avif")
          ("svg" "image/svg+xml")
          ("ico" "image/x-icon")
          (_ (mailcap-extension-to-mime ext)))))))

(defun org-static-blog-template (title content &optional description image url)
  "Create the HTML page template with TITLE and CONTENT.
Optional arguments DESCRIPTION, IMAGE, and URL populate meta and
Open Graph tags when enabled."
  (let ((safe-title (org-static-blog--escape-attr title))
        (safe-desc (org-static-blog--escape-attr description))
        (safe-url (org-static-blog--escape-attr url))
        (safe-pub-title (org-static-blog--escape-attr org-static-blog-publish-title))
        (atom-url (org-static-blog--escape-attr
                   (org-static-blog-get-absolute-url "atom.xml")))
        (og-img (or (and image (org-static-blog-get-absolute-url image))
                    (and (not (string-empty-p org-static-blog-image))
                         (org-static-blog-get-absolute-url org-static-blog-image)))))
    (concat
     "<!DOCTYPE html>\n"
     "<html lang=\"" (org-static-blog--escape-attr org-static-blog-langcode) "\">\n"
     "<head>\n"
     "<meta charset=\"UTF-8\">\n"
     (when safe-desc
       (format "<meta name=\"description\" content=\"%s\">\n" safe-desc))
     (format "<link rel=\"alternate\"\n      type=\"application/atom+xml\"\n      href=\"%s\"\n      title=\"%s\">\n"
             atom-url safe-pub-title)
     "<title>" title "</title>\n"
     (when org-static-blog-enable-og-tags
       (concat
        (format "<meta property=\"og:title\" content=\"%s\">\n" safe-title)
        "<meta property=\"og:type\" content=\"article\">\n"
        (when safe-desc
          (format "<meta property=\"og:description\" content=\"%s\">\n" safe-desc))
        (when safe-url
          (format "<meta property=\"og:url\" content=\"%s\">\n" safe-url))
        (when og-img
          (format "<meta property=\"og:image\" content=\"%s\">\n"
                  (org-static-blog--escape-attr og-img)))))
     org-static-blog-page-header
     "</head>\n"
     "<body>\n"
     "<header>\n"
     org-static-blog-page-preamble
     "</header>\n"
     "<main>\n"
     content
     "</main>\n"
     "<footer>\n"
     org-static-blog-page-postamble
     "</footer>\n"
     "</body>\n"
     "</html>\n")))

(defun org-static-blog-gettext (text-id)
  "Return localized text for TEXT-ID.
Depends on `org-static-blog-langcode' and `org-static-blog-texts'."
  (if-let* ((text-node (alist-get text-id org-static-blog-texts))
            (text-lang-node (assoc org-static-blog-langcode text-node)))
      (cdr text-lang-node)
    (format "[%s:%s]" (symbol-name text-id) org-static-blog-langcode)))

;;;###autoload
(defun org-static-blog-publish (&optional force-render)
  "Render all blog posts, the index, archive, tags, Atom feed, and static files.
Only blog posts that changed since the HTML was created are
re-rendered.

With a prefix argument FORCE-RENDER, all blog posts are re-rendered
unconditionally."
  (interactive "P")
  (let ((posts-dir (org-static-blog--resolve-posts-directory))
        (drafts-dir (org-static-blog--resolve-drafts-directory))
        (static-dir (org-static-blog--resolve-static-directory))
        (publish-dir (org-static-blog--resolve-publish-directory)))
    (make-directory posts-dir t)
    (make-directory drafts-dir t)
    (make-directory static-dir t)
    (make-directory publish-dir t)
    (let ((post-files (org-static-blog-get-post-filenames)))
      (unless post-files
        (user-error "No posts found in %s; aborting publish" posts-dir))
      (dolist (file (append post-files
                            (org-static-blog-get-draft-filenames)))
        (when (or force-render (org-static-blog-needs-publishing-p file))
          (org-static-blog-publish-file file)))
      (org-static-blog--copy-static-files)
      ;; Don't spam too many deprecation warnings:
      (let ((org-static-blog-enable-deprecation-warning nil))
        (org-static-blog-assemble-index)
        (org-static-blog-assemble-atom)
        (org-static-blog-assemble-archive)
        (when org-static-blog-enable-tags
          (org-static-blog-assemble-tags))))))

(defun org-static-blog-needs-publishing-p (post-filename)
  "Check whether POST-FILENAME was changed since last render."
  (let ((pub-filename
         (org-static-blog-matching-publish-filename post-filename)))
    (not (and (file-exists-p pub-filename)
              (file-newer-than-file-p pub-filename post-filename)))))

(defun org-static-blog-matching-publish-filename (post-filename)
  "Generate HTML file name for POST-FILENAME."
  (file-name-concat
   (org-static-blog--resolve-publish-directory)
   (org-static-blog-get-post-public-path post-filename)))

(defun org-static-blog-get-post-filenames ()
  "Return a list of all posts."
  (let ((posts-dir (org-static-blog--resolve-posts-directory)))
    (when (file-directory-p posts-dir)
      (directory-files-recursively posts-dir ".*\\.org$"))))

(defun org-static-blog-get-draft-filenames ()
  "Return a list of all drafts."
  (let ((drafts-dir (org-static-blog--resolve-drafts-directory)))
    (when (file-directory-p drafts-dir)
      (directory-files-recursively drafts-dir ".*\\.org$"))))

(defun org-static-blog-file-buffer (file)
  "Return the buffer open with a full filepath FILE, or nil."
  (make-directory (file-name-directory file) t)
  (find-buffer-visiting file))

(defmacro org-static-blog-with-find-file (file contents &rest body)
  "Execute BODY in FILE after inserting CONTENTS.
The buffer is disposed after the macro exits unless it already existed."
  (declare (indent 2))
  `(save-excursion
     (let ((current-buffer (current-buffer))
           (buffer-exists (org-static-blog-file-buffer ,file))
           (auto-insert nil)
           (content-str ,contents)
           result)
       (if buffer-exists
           (switch-to-buffer buffer-exists)
         (find-file ,file))
       (erase-buffer)
       (insert content-str)
       (setq result (progn ,@body))
       (basic-save-buffer)
       (unless buffer-exists
         (kill-buffer))
       (switch-to-buffer current-buffer)
       result)))

(defun org-static-blog--parse-post-metadata (post-filename)
  "Parse and return a plist of metadata from POST-FILENAME in a single pass.
Keys: `:date', `:title', `:description', `:image', `:tags'."
  (let ((case-fold-search t)
        date title description image tags)
    (with-temp-buffer
      (insert-file-contents post-filename)
      (goto-char (point-min))
      (while (re-search-forward
              "^#\\+\\(date\\|title\\|description\\|image\\|filetags\\):[ \t]*\\(.+\\)$"
              nil t)
        (let ((key (downcase (match-string 1)))
              (val (string-trim (match-string 2))))
          (pcase key
            ("date"
             (when (string-match "\\`[[<]?\\([^]>]+\\)[]>]?\\'" val)
               (setq date (date-to-time (match-string 1 val)))))
            ("title"
             (unless (string-empty-p val)
               (setq title val)))
            ("description"
             (unless (string-empty-p val)
               (setq description val)))
            ("image"
             (unless (string-empty-p val)
               (setq image val)))
            ("filetags"
             (setq tags (if (string-match "\\`:\\(.*\\):\\'" val)
                            (split-string (match-string 1 val) ":" t)
                          (split-string val nil t))))))))
    (unless title
      (display-warning
       'org-static-blog
       (format "%s file does not have a title, using %s as the title"
               post-filename post-filename))
      (setq title post-filename))
    (list :date (or date (time-since 0))
          :title title
          :description description
          :image image
          :tags tags)))

(defun org-static-blog-get-date (post-filename)
  "Extract the `#+date:' from POST-FILENAME as date-time."
  (plist-get (org-static-blog--parse-post-metadata post-filename) :date))

(defun org-static-blog-get-title (post-filename)
  "Extract the `#+title:' from POST-FILENAME."
  (plist-get (org-static-blog--parse-post-metadata post-filename) :title))

(defun org-static-blog-get-description (post-filename)
  "Extract the `#+description:' from POST-FILENAME."
  (plist-get (org-static-blog--parse-post-metadata post-filename) :description))

(defun org-static-blog-get-image (post-filename)
  "Extract the `#+image:' from POST-FILENAME."
  (plist-get (org-static-blog--parse-post-metadata post-filename) :image))

(defun org-static-blog-get-tags (post-filename)
  "Extract the `#+filetags:' from POST-FILENAME as list of strings."
  (plist-get (org-static-blog--parse-post-metadata post-filename) :tags))

(defun org-static-blog-get-tag-tree ()
  "Return an association list of tags to filenames.
For example, `((\"foo\" \"file1.org\" \"file2.org\") (\"bar\" \"file2.org\"))'."
  (let ((tag-tree nil))
    (dolist (post-filename (org-static-blog-get-post-filenames))
      (let ((tags (org-static-blog-get-tags post-filename)))
        (dolist (tag (remove org-static-blog-atom-excluded-tag tags))
          (if-let* ((existing (assoc-string tag tag-tree t)))
              (push post-filename (cdr existing))
            (push (cons tag (list post-filename)) tag-tree)))))
    tag-tree))

(defun org-static-blog--preview-region ()
  "Find the start and end of the preview in the current buffer."
  (goto-char (point-min))
  (when (and (search-forward "<article>" nil t)
             (search-forward "</header>\n" nil t))
    (let ((body-start (point))
          (body-end (save-excursion
                      (if (re-search-forward "<footer>\\|</article>" nil t)
                          (match-beginning 0)
                        (point-max)))))
      (goto-char body-start)
      (if org-static-blog-preview-end
          (when (or (search-forward (or org-static-blog-preview-start "<p>") body-end t)
                    (search-forward "<p>" body-end t))
            (let ((start (match-beginning 0)))
              (or (search-forward org-static-blog-preview-end body-end t)
                  (search-forward "</p>" body-end t))
              (buffer-substring-no-properties start (point))))
        (when (search-forward (or org-static-blog-preview-start "<p>") body-end t)
          (let ((start (match-beginning 0)))
            (when (search-forward "</p>" body-end t)
              (buffer-substring-no-properties start (point)))))))))

(defun org-static-blog-get-preview (post-filename)
  "Get title, date, tags, and preview snippet from POST-FILENAME as an <article>."
  (with-temp-buffer
    (insert-file-contents (org-static-blog-matching-publish-filename post-filename))
    (let* ((meta (org-static-blog--parse-post-metadata post-filename))
           (post-title (plist-get meta :title))
           (post-date (plist-get meta :date))
           (post-url (org-static-blog--escape-attr (org-static-blog-get-post-url post-filename)))
           (preview-region (org-static-blog--preview-region))
           (post-ellipsis
            (if (and preview-region (search-forward "<p>" nil t))
                (concat (when org-static-blog-preview-link-p
                          (format "<a href=\"%s\">" post-url))
                        org-static-blog-preview-ellipsis
                        (when org-static-blog-preview-link-p "</a>\n"))
              ""))
           (title-link
            (format "<h1 class=\"post-title preview-title\"><a href=\"%s\">%s</a></h1>"
                    post-url post-title))
           (taglist-html
            (format "<div class=\"taglist\">%s</div>\n"
                    (org-static-blog-post-preamble-taglist post-filename meta)))
           (headline-block
            (concat "<div class=\"headline\">" title-link taglist-html "</div>"))
           (date-link
            (format-time-string (concat "<div class=\"post-date\">"
                                        (org-static-blog-gettext 'date-format)
                                        "</div>\n")
                                post-date)))
      (concat
       "<article>\n<header>\n"
       (if org-static-blog-preview-date-first-p
           (concat date-link headline-block "\n")
         (concat headline-block date-link))
       "</header>\n"
       preview-region
       post-ellipsis
       "</article>\n"))))

(defun org-static-blog-get-post-content (post-filename &optional exclude-title)
  "Get the rendered HTML <article> (or inner body) from POST-FILENAME.
If EXCLUDE-TITLE is non-nil, return only the inner body without the
outer <article> wrapper, post headline, tags, or comments.
Page <header> and <footer> are excluded."
  (let ((publish-filename (org-static-blog-matching-publish-filename post-filename)))
    (with-temp-buffer
      (insert-file-contents publish-filename)
      (if exclude-title
          (buffer-substring-no-properties
           (progn
             (goto-char (point-min))
             (search-forward "<article>")
             (search-forward "</header>\n")
             (point))
           (progn
             (goto-char (point-max))
             (search-backward "</article>")
             (search-backward "<footer>\n")
             (goto-char (match-beginning 0))
             (point)))
        (let ((start (progn
                       (goto-char (point-min))
                       (search-forward "<article>")
                       (match-beginning 0)))
              (body-end (progn
                          (goto-char (point-max))
                          (search-backward "</article>")
                          (search-backward "<footer>\n")
                          (match-beginning 0))))
          (concat (buffer-substring-no-properties start body-end)
                  "</article>\n"))))))

(defun org-static-blog-get-absolute-url (relative-url)
  "Return absolute URL based on RELATIVE-URL."
  (org-static-blog--concat-to-dir org-static-blog-publish-url relative-url))

(defun org-static-blog-get-post-url (post-filename)
  "Return absolute URL to the published POST-FILENAME."
  (org-static-blog-get-absolute-url
   (org-static-blog-get-post-public-path post-filename)))

(defun org-static-blog-get-post-public-path (post-filename)
  "Return post filepath in public directory for POST-FILENAME."
  (let* ((true-post-filename (file-truename post-filename))
         (true-posts-directory (file-truename (org-static-blog--resolve-posts-directory)))
         (root-dir (if (string-prefix-p true-posts-directory true-post-filename)
                       true-posts-directory
                     (file-truename (org-static-blog--resolve-drafts-directory)))))
    (file-name-with-extension
     (file-relative-name true-post-filename root-dir)
     "html")))

(defun org-static-blog-get-relative-path (post-filename)
  "Return filepath of POST-FILENAME as HTML relative to posts directory."
  (file-name-with-extension
   (file-relative-name (expand-file-name post-filename)
                       (org-static-blog--resolve-posts-directory))
   "html"))

;;;###autoload
(defun org-static-blog-publish-file (post-filename)
  "Publish a single POST-FILENAME.
The index, archive, tags, and Atom feed are not updated."
  (interactive "f")
  (let ((meta (org-static-blog--parse-post-metadata post-filename)))
    (org-static-blog-with-find-file
        (org-static-blog-matching-publish-filename post-filename)
        (org-static-blog-template
         (plist-get meta :title)
         (concat
          "<article>\n"
          (org-static-blog-post-preamble post-filename meta)
          (org-static-blog-render-post-content post-filename)
          (org-static-blog-post-postamble post-filename meta)
          "</article>\n")
         (plist-get meta :description)
         (plist-get meta :image)
         (org-static-blog-get-post-url post-filename)))))

(defun org-static-blog-render-post-content (post-filename)
  "Render blog content of POST-FILENAME as bare HTML without header."
  (let ((org-html-doctype "html5")
        (org-html-html5-fancy t)
        (buffer-exists (org-static-blog-file-buffer post-filename)))
    (with-temp-buffer
      (if buffer-exists
          (insert-buffer-substring buffer-exists)
        (insert-file-contents post-filename))
      (org-mode)
      (goto-char (point-min))
      (org-map-entries
       (lambda ()
         (setq org-map-continue-from (point))
         (org-cut-subtree))
       org-static-blog-no-post-tag)
      (org-export-as 'org-static-blog-post-bare nil nil nil nil))))

(defun org-static-blog--linkify-heading-tags (heading-html)
  "Convert Org heading tag <span> elements in HEADING-HTML into links to tag pages."
  (if (string-match "\\(<span class=\"tag\">\\)\\(.*\\)\\(</span></h[1-6]>\\)" heading-html)
      (let* ((prefix (substring heading-html 0 (match-end 1)))
             (tags-inner (match-string 2 heading-html))
             (suffix (substring heading-html (match-beginning 3)))
             (linked-tags
              (replace-regexp-in-string
               "<span class=\"[^\"]+\">\\([^<]+\\)</span>"
               (lambda (tag-match)
                 (let ((tag-text (match-string 1 tag-match)))
                   (format "<a href=\"%s\">%s</a>"
                           (org-static-blog--escape-attr
                            (org-static-blog-get-absolute-url
                             (concat "tag-" (downcase tag-text) ".html")))
                           tag-text)))
               tags-inner t t)))
        (concat prefix linked-tags suffix))
    heading-html))

(defun org-static-blog--collapsible-headline (headline contents info)
  "Transcode HEADLINE with CONTENTS and INFO into a collapsible <details> element."
  (let ((html (org-html-headline headline (or contents "") info)))
    (if (and (stringp html)
             (string-match
              "\\`<div id=\"\\([^\"]+\\)\" class=\"outline-\\([234]\\)\">[\n\r ]*\\(<h\\2[^>]*>\\(?:.\\|\n\\)*?</h\\2>\\)[\n\r ]*\\(\\(?:.\\|\n\\)*\\)</div>[\n\r ]*\\'"
              html))
        (let ((id (match-string 1 html))
              (level (match-string 2 html))
              (heading (match-string 3 html))
              (body (match-string 4 html)))
          (format "<details id=\"%s\" class=\"outline-%s\">\n<summary>%s</summary>\n%s</details>\n"
                  id
                  level
                  (org-static-blog--linkify-heading-tags heading)
                  body))
      html)))

(org-export-define-derived-backend 'org-static-blog-post-bare 'html
  :translate-alist '((template . (lambda (contents _info) contents))
                     (headline . org-static-blog--collapsible-headline)))

(defun org-static-blog--sort-posts-by-date (post-filenames &optional ascending)
  "Sort POST-FILENAMES by date using Schwartzian transform.
Sort in ascending order when ASCENDING is non-nil, otherwise descending."
  (let ((decorated (mapcar (lambda (f) (cons (org-static-blog-get-date f) f))
                           post-filenames)))
    (mapcar #'cdr
            (sort decorated
                  (if ascending
                      (lambda (x y) (time-less-p (car x) (car y)))
                    (lambda (x y) (time-less-p (car y) (car x))))))))

(defun org-static-blog-assemble-index ()
  "Assemble the blog index page.
The index page contains the last `org-static-blog-index-length'
posts as full text posts."
  (let ((post-filenames (org-static-blog--sort-posts-by-date
                         (org-static-blog-get-post-filenames) t)))
    (org-static-blog-assemble-multipost-page
     (file-name-concat (org-static-blog--resolve-publish-directory)
                       org-static-blog-index-file)
     (last post-filenames org-static-blog-index-length)
     org-static-blog-index-front-matter)))

(defun org-static-blog-assemble-multipost-page (pub-filename post-filenames &optional front-matter)
  "Assemble a page PUB-FILENAME containing POST-FILENAMES.
Optional FRONT-MATTER is prepended to the page content."
  (let ((sorted-posts (org-static-blog--sort-posts-by-date post-filenames nil))
        (archive-url (org-static-blog--escape-attr
                      (org-static-blog-get-absolute-url org-static-blog-archive-file))))
    (org-static-blog-with-find-file
        pub-filename
        (org-static-blog-template
         org-static-blog-publish-title
         (concat
          (or front-matter "")
          (mapconcat
           (if org-static-blog-use-preview
               #'org-static-blog-get-preview
             #'org-static-blog-get-post-content)
           sorted-posts "")
          (format "<div id=\"archive\">\n<a href=\"%s\">%s</a>\n</div>\n"
                  archive-url
                  (org-static-blog-gettext 'other-posts)))))))

(defun org-static-blog-post-preamble (post-filename &optional meta)
  "Return the formatted date and headline of POST-FILENAME.
If META is non-nil, reuse the pre-parsed metadata plist."
  (let* ((meta (or meta (org-static-blog--parse-post-metadata post-filename)))
         (post-url (org-static-blog--escape-attr (org-static-blog-get-post-url post-filename)))
         (title (plist-get meta :title))
         (date (plist-get meta :date)))
    (concat
     "<header>\n"
     org-static-blog-post-preamble-text
     "<div class=\"headline\">"
     (format "<h1 class=\"post-title\"><a href=\"%s\">%s</a></h1>" post-url title)
     (format "<div class=\"taglist\">%s</div>\n"
             (org-static-blog-post-preamble-taglist post-filename meta))
     "</div>"
     (format "<div class=\"post-date\">%s</div>\n"
             (format-time-string (org-static-blog-gettext 'date-format) date))
     "</header>\n")))

(defun org-static-blog--filter-visible-tags (tags)
  "Filter out excluded and no-comments tags from TAGS."
  (remove org-static-blog-no-comments-tag
          (remove org-static-blog-atom-excluded-tag tags)))

(defun org-static-blog-post-preamble-taglist (post-filename &optional meta)
  "Return the colon-delimited tag list of POST-FILENAME for the post preamble.
If META is non-nil, reuse the pre-parsed metadata plist."
  (let* ((meta (or meta (org-static-blog--parse-post-metadata post-filename)))
         (tags (org-static-blog--filter-visible-tags (plist-get meta :tags))))
    (if org-static-blog-enable-tags
        (concat
         (mapconcat
          (lambda (tag)
            (format ":<a href=\"%s\">%s</a>"
                    (org-static-blog--escape-attr
                     (org-static-blog-get-absolute-url
                      (concat "tag-" (downcase tag) ".html")))
                    tag))
          tags "")
         ":")
      ":")))

(defun org-static-blog-post-taglist (post-filename &optional meta)
  "Return the tag list of POST-FILENAME for the post postamble.
If META is non-nil, reuse the pre-parsed metadata plist."
  (let* ((meta (or meta (org-static-blog--parse-post-metadata post-filename)))
         (tags (org-static-blog--filter-visible-tags (plist-get meta :tags))))
    (if (and tags org-static-blog-enable-tags)
        (concat
         (format "<a href=\"%s\">%s:</a> "
                 (org-static-blog--escape-attr
                  (org-static-blog-get-absolute-url org-static-blog-tags-file))
                 (org-static-blog-gettext 'tags))
         (mapconcat
          (lambda (tag)
            (format "<a href=\"%s\">%s</a> "
                    (org-static-blog--escape-attr
                     (org-static-blog-get-absolute-url
                      (concat "tag-" (downcase tag) ".html")))
                    tag))
          tags ""))
      "")))

(defun org-static-blog-post-postamble (post-filename &optional meta)
  "Return the tag list and comment box at the end of POST-FILENAME.
If META is non-nil, reuse the pre-parsed metadata plist."
  (let* ((meta (or meta (org-static-blog--parse-post-metadata post-filename)))
         (tags (plist-get meta :tags)))
    (concat "<footer>\n"
            "<div class=\"post-taglist\">"
            (org-static-blog-post-taglist post-filename meta)
            "</div>\n"
            (if (or (string-empty-p org-static-blog-post-comments)
                    (member org-static-blog-no-comments-tag tags))
                ""
              (concat "<div id=\"comments\">"
                      org-static-blog-post-comments
                      "</div>\n"))
            org-static-blog-post-postamble-text
            "</footer>\n")))

(defun org-static-blog--prune-atom-items (items)
  "Limit ITEMS to `org-static-blog-atom-max-entries' if configured."
  (if (and org-static-blog-atom-max-entries (> org-static-blog-atom-max-entries 0))
      (let ((excess (- (length items) org-static-blog-atom-max-entries)))
        (if (> excess 0) (butlast items excess) items))
    items))

(defun org-static-blog--atom-filename (&optional tag)
  "Return full path to the Atom file for the given TAG."
  (file-name-concat
   (org-static-blog--resolve-publish-directory)
   (concat tag (when tag "-") "atom.xml")))

(defun org-static-blog--format-atom-date (time)
  "Format TIME as an RFC 3339 UTC timestamp required by Atom 1.0."
  (format-time-string "%Y-%m-%dT%H:%M:%SZ" time t))

(defun org-static-blog--write-atom (items &optional tag)
  "Generate an Atom feed file for ITEMS and optional TAG."
  (let* ((title (format "%s%s"
                        org-static-blog-publish-title
                        (if tag (concat " - " tag) "")))
         (author-name (if (and org-static-blog-atom-author
                               (not (string-empty-p org-static-blog-atom-author)))
                          org-static-blog-atom-author
                        org-static-blog-publish-title))
         (logo-rel (or (and org-static-blog-atom-logo
                            (not (string-empty-p org-static-blog-atom-logo))
                            org-static-blog-atom-logo)
                       (and (not (string-empty-p org-static-blog-image))
                            org-static-blog-image)))
         (logo-url (and logo-rel (org-static-blog-get-absolute-url logo-rel)))
         (icon-url (and org-static-blog-atom-icon
                        (not (string-empty-p org-static-blog-atom-icon))
                        (org-static-blog-get-absolute-url org-static-blog-atom-icon)))
         (site-url (format "%s%s"
                           org-static-blog-publish-url
                           (if tag (concat "/tag-" (downcase tag) ".html") "")))
         (feed-url (org-static-blog-get-absolute-url
                    (concat tag (when tag "-") "atom.xml")))
         (sorted-items (sort (copy-sequence items)
                             (lambda (x y) (time-less-p (car y) (car x)))))
         (pruned-items (org-static-blog--prune-atom-items sorted-items))
         (latest-time (if pruned-items (caar pruned-items) (current-time))))
    (org-static-blog-with-find-file
        (org-static-blog--atom-filename tag)
        (concat "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n"
                "<feed xmlns=\"http://w3.org\">\n"
                "  <title><![CDATA[" title "]]></title>\n"
                "  <id>" (org-static-blog--escape-attr feed-url) "</id>\n"
                "  <author>\n"
                "    <name><![CDATA[" author-name "]]></name>\n"
                "  </author>\n"
                "  <link rel=\"license\" type=\"text/html\" href=\"https://creativecommons.org\"/>\n"
                "  <rights type=\"text\">This work is licensed under a Creative Commons Attribution 4.0 International License.</rights>\n"
                (when logo-url
                  (format "  <logo>%s</logo>\n"
                          (org-static-blog--escape-attr logo-url)))
                (when icon-url
                  (format "  <icon>%s</icon>\n"
                          (org-static-blog--escape-attr icon-url)))
                "  <link rel=\"self\" type=\"application/atom+xml\" href=\""
                (org-static-blog--escape-attr feed-url) "\"/>\n"
                "  <link rel=\"alternate\" type=\"text/html\" href=\""
                (org-static-blog--escape-attr site-url) "\"/>\n"
                "  <updated>" (org-static-blog--format-atom-date latest-time) "</updated>\n"
                org-static-blog-atom-extra
                (mapconcat #'cdr pruned-items "")
                "</feed>\n"))))

(defun org-static-blog-assemble-atom ()
  "Assemble the blog Atom feed."
  (let ((atom-items nil)
        (atom-tag-items nil))
    (dolist (post-filename (org-static-blog-get-post-filenames))
      (let* ((meta (org-static-blog--parse-post-metadata post-filename))
             (atom-date (plist-get meta :date))
             (tags (plist-get meta :tags)))
        (when (or (null org-static-blog-atom-excluded-tag)
                  (not (member org-static-blog-atom-excluded-tag tags)))
          (let* ((atom-text (org-static-blog-get-atom-item post-filename meta))
                 (item (cons atom-date atom-text)))
            (push item atom-items)
            (when org-static-blog-enable-tag-atom
              (dolist (tag tags)
                (let ((items (cons item (cdr (assoc-string tag atom-tag-items t)))))
                  (setf (alist-get tag atom-tag-items nil nil #'string-equal) items))))))))
    (org-static-blog--write-atom atom-items)
    (dolist (x atom-tag-items)
      (org-static-blog--write-atom (cdr x) (car x)))))

(defun org-static-blog-get-atom-item (post-filename &optional meta)
  "Assemble Atom <entry> from POST-FILENAME.
If META is non-nil, reuse the pre-parsed metadata plist."
  (let* ((meta (or meta (org-static-blog--parse-post-metadata post-filename)))
         (title (plist-get meta :title))
         (date (plist-get meta :date))
         (description (plist-get meta :description))
         (image (plist-get meta :image))
         (tags (plist-get meta :tags))
         (post-url (org-static-blog-get-post-url post-filename))
         (encoded-url (url-encode-url post-url))
         (iso-date (org-static-blog--format-atom-date date))
         (image-url (and image
                         (not (string-empty-p image))
                         (url-encode-url (org-static-blog-get-absolute-url image))))
         (image-mime (and image-url (org-static-blog--image-mime-type image))))
    (concat
     "<entry>\n"
     "  <title><![CDATA[" title "]]></title>\n"
     "  <id>" encoded-url "</id>\n"
     "  <link rel=\"alternate\" type=\"text/html\" href=\"" encoded-url "\"/>\n"
     (when image-url
       (if image-mime
           (format "  <link rel=\"enclosure\" type=\"%s\" href=\"%s\"/>\n"
                   (org-static-blog--escape-attr image-mime)
                   (org-static-blog--escape-attr image-url))
         (format "  <link rel=\"enclosure\" href=\"%s\"/>\n"
                 (org-static-blog--escape-attr image-url))))
     "  <published>" iso-date "</published>\n"
     "  <updated>" iso-date "</updated>\n"
     (when description
       (concat "  <summary><![CDATA[" description "]]></summary>\n"))
     (if (and tags org-static-blog-enable-tags)
         (mapconcat (lambda (tag)
                      (format "  <category term=\"%s\"/>\n"
                              (org-static-blog--escape-attr tag)))
                    tags "")
       "")
     "  <content type=\"html\"><![CDATA[\n"
     (org-static-blog-get-post-content post-filename t)
     "  ]]></content>\n"
     "</entry>\n")))

(defun org-static-blog-assemble-archive ()
  "Re-render the blog archive page."
  (let ((archive-filename (file-name-concat
                           (org-static-blog--resolve-publish-directory)
                           org-static-blog-archive-file))
        (post-filenames (org-static-blog--sort-posts-by-date
                         (org-static-blog-get-post-filenames) nil)))
    (org-static-blog-with-find-file
        archive-filename
        (org-static-blog-template
         org-static-blog-publish-title
         (concat
          (format "<h1 class=\"title\">%s</h1>\n" (org-static-blog-gettext 'archive))
          (mapconcat #'org-static-blog-get-post-summary post-filenames ""))))))

(defun org-static-blog-get-post-summary (post-filename)
  "Assemble post summary for an archive page for POST-FILENAME."
  (let* ((meta (org-static-blog--parse-post-metadata post-filename))
         (date (plist-get meta :date))
         (title (plist-get meta :title))
         (post-url (org-static-blog--escape-attr (org-static-blog-get-post-url post-filename))))
    (concat
     "<article>\n<header>\n"
     "<div class=\"post-date\">"
     (format-time-string (org-static-blog-gettext 'date-format) date)
     "</div>"
     "<div class=\"headline\">"
     (format "<h2 class=\"post-title\"><a href=\"%s\">%s</a></h2>"
             post-url title)
     (format "<div class=\"taglist\">%s</div>\n"
             (org-static-blog-post-preamble-taglist post-filename meta))
     "</div>\n"
     "</header>\n</article>\n")))

(defun org-static-blog-assemble-tags ()
  "Render the tag archive and tag pages."
  (org-static-blog-assemble-tags-archive)
  (dolist (tag (org-static-blog-get-tag-tree))
    (org-static-blog-assemble-multipost-page
     (file-name-concat
      (org-static-blog--resolve-publish-directory)
      (concat "tag-" (downcase (car tag)) ".html"))
     (cdr tag)
     (format "<h1 class=\"title\">%s \"%s\":</h1>"
             (org-static-blog-gettext 'posts-tagged)
             (car tag)))))

(defun org-static-blog-assemble-tags-archive-tag (tag)
  "Assemble single TAG entry for all filenames."
  (let ((post-filenames (org-static-blog--sort-posts-by-date (cdr tag) t)))
    (concat (format "<h1 class=\"tags-title\">%s \"%s\":</h1>\n"
                    (org-static-blog-gettext 'posts-tagged)
                    (downcase (car tag)))
            (mapconcat #'org-static-blog-get-post-summary post-filenames ""))))

(defun org-static-blog-assemble-tags-archive ()
  "Assemble the blog tag archive page."
  (let ((tags-archive-filename (file-name-concat
                                (org-static-blog--resolve-publish-directory)
                                org-static-blog-tags-file))
        (tag-tree (sort (org-static-blog-get-tag-tree)
                        (lambda (x y) (string-greaterp (car y) (car x))))))
    (org-static-blog-with-find-file
        tags-archive-filename
        (org-static-blog-template
         org-static-blog-publish-title
         (concat
          (format "<h1 class=\"title\">%s</h1>\n" (org-static-blog-gettext 'tags))
          (mapconcat #'org-static-blog-assemble-tags-archive-tag tag-tree ""))))))

(defun org-static-blog--navigate-post (ascending)
  "Open adjacent post in chronological order.
If ASCENDING is non-nil, move forward chronologically; otherwise move backward."
  (let ((posts (org-static-blog--sort-posts-by-date
                (org-static-blog-get-post-filenames) ascending))
        (current-name (file-name-nondirectory (buffer-file-name))))
    (while (and posts
                (not (string-equal current-name
                                   (file-name-nondirectory (car posts)))))
      (setq posts (cdr posts)))
    (if (cdr posts)
        (find-file (cadr posts))
      (message "%s" (org-static-blog-gettext (if ascending 'no-next-post 'no-prev-post))))))

(defun org-static-blog-open-previous-post ()
  "Open previous blog post."
  (interactive)
  (org-static-blog--navigate-post nil))

(defun org-static-blog-open-next-post ()
  "Open next blog post."
  (interactive)
  (org-static-blog--navigate-post t))

(defun org-static-blog-open-matching-publish-file ()
  "Open HTML for current post."
  (interactive)
  (find-file (org-static-blog-matching-publish-filename (buffer-file-name))))

;;;###autoload
(defun org-static-blog-create-new-post (&optional draft)
  "Create a new blog post (or draft if DRAFT is non-nil).
Prompts for a title and proposes a file name."
  (interactive)
  (let* ((title (read-string (org-static-blog-gettext 'title)))
         (target-dir (if draft
                         (org-static-blog--resolve-drafts-directory)
                       (org-static-blog--resolve-posts-directory))))
    (make-directory target-dir t)
    (find-file (file-name-concat
                target-dir
                (read-string (org-static-blog-gettext 'filename)
                             (concat (format-time-string "%Y-%m-%d-" (current-time))
                                     (replace-regexp-in-string
                                      org-static-blog-suggested-filename-cleaning-regexp
                                      "-" (downcase title))
                                     ".org"))))
    (insert "#+title: " title "\n"
            "#+date: " (format-time-string "<%Y-%m-%d %H:%M>") "\n"
            "#+description: \n"
            "#+filetags: ")))

;;;###autoload
(defun org-static-blog-create-new-draft ()
  "Create a new blog draft."
  (interactive)
  (org-static-blog-create-new-post t))

;;;###autoload
(define-derived-mode org-static-blog-mode org-mode "OSB"
  "Blogging with `org-mode' and Emacs."
  :group 'org-static-blog)

;; Key bindings
(defvar-keymap org-static-blog-mode-map
  :doc "Keymap for `org-static-blog-mode'."
  "C-c C-f" #'org-static-blog-open-next-post
  "C-c C-b" #'org-static-blog-open-previous-post
  "C-c C-p" #'org-static-blog-open-matching-publish-file
  "C-c C-n" #'org-static-blog-create-new-post
  "C-c C-d" #'org-static-blog-create-new-draft)

(provide 'org-static-blog)
;;; org-static-blog.el ends here
