/*
 * qemu-readdir-errno.c: preloaded into CMake in the qemu-user build chroot (build-packages.sh).
 *
 * Under qemu-user a PIE guest's brk cannot grow, so glibc's malloc falls back to mmap and leaves
 * errno at ENOMEM after a successful allocation. CMake's kwsys Directory::Load() reads a
 * directory with `errno = 0; while (readdir()) names.emplace_back(...)` and treats a non-zero
 * errno afterwards as a read error: it then keeps the names but not the directory's path, so
 * every FileIsDirectory() check fails and find_package skips the matching config dirs (Qt6Gui,
 * Qt6QmlWorkerScript...) whenever an emplace_back happened to grow the heap.
 *
 * readdir() here clears errno before each call and restores the caller's value after an entry,
 * so at the end of a directory errno is 0 unless the read itself failed. Natively brk failures are
 * rare enough that this never shows; drop when kwsys resets errno per readdir() call.
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>

struct dirent *readdir(DIR *dir)
{
	static struct dirent *(*real_readdir)(DIR *);
	struct dirent *entry;
	int saved = errno;

	if (!real_readdir)
		real_readdir = (struct dirent *(*)(DIR *))dlsym(RTLD_NEXT, "readdir");
	errno = 0;
	entry = real_readdir(dir);
	if (entry)
		errno = saved;
	return entry;
}
