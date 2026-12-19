;;; Directory Local Variables            -*- no-byte-compile: t; lexical-binding: t; -*-
((nil . ((eval . (defun my/org-static-blog-run-tests ()
                   "Load and run all ERT tests for org-static-blog."
                   (interactive)
                   (let* ((root (file-name-as-directory
                                 (file-truename
                                  (or (and (fboundp 'projectile-project-root)
                                           (projectile-project-root))
                                      (locate-dominating-file default-directory ".dir-locals.el")
                                      default-directory))))
                          (main-file (expand-file-name "org-static-blog.el" root))
                          (test-file (expand-file-name "org-static-blog-tests.el" root)))
                     (load-file main-file)
                     (load-file test-file)
                     (ert-run-tests-interactively "^org-static-blog")))))))
