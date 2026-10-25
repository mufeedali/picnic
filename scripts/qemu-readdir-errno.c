/*
 * Preloaded into CMake under qemu-user (build-packages.sh). There malloc can leave errno at ENOMEM
 * after succeeding, and kwsys's Directory::Load() then takes the end of a readdir() loop for a
 * read error, so find_package skips config dirs. readdir() here keeps errno 0 unless the read
 * failed. Drop when kwsys resets errno per readdir() call.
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
