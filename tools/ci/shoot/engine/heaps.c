/* Опыт: уживаются ли в одном процессе две кучи на одном brk - подставленная через LD_PRELOAD и своя у связки, открытой с RTLD_DEEPBIND.
   heaps <deep|flat> <сколько потоков программы> <кругов>. Код 0 и «меток испорчено 0» - уживаются. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

void main_whose(const char *who);
long main_work(int rounds, unsigned seed);
static int rounds;
static long bad;

static void *own(void *a) {
	long b = main_work(rounds, 100 + (unsigned)(long)a);
	__sync_fetch_and_add(&bad, b);
	return NULL;
}

int main(int c, char **v) {
	int deep = !strcmp(v[1], "deep"), men = atoi(v[2]);
	rounds = atoi(v[3]);
	setvbuf(stdout, NULL, _IONBF, 0);
	void *h = dlopen("./heaplib.so", RTLD_NOW | (deep ? RTLD_DEEPBIND : 0));
	if (!h) {
		printf("%s\n", dlerror());
		return 3;
	}
	void (*whose)(const char *) = dlsym(h, "lib_whose");
	long (*work)(int, unsigned) = dlsym(h, "lib_work");
	main_whose("программа");
	whose("связка");
	char *from = sbrk(0);
	pthread_t t[16];
	for (long i = 0; i < men; i++)
		pthread_create(&t[i], NULL, own, (void *)i);
	/* Главный поток, как в игре: то сам, то через связку. */
	for (int r = 0; r < rounds; r += 5) {
		__sync_fetch_and_add(&bad, work(5, 7 + r));
		__sync_fetch_and_add(&bad, main_work(1, 9 + r));
	}
	for (int i = 0; i < men; i++)
		pthread_join(t[i], NULL);
	printf("меток испорчено %ld, brk сдвинут на %ld КБ\n", bad, (long)((char *)sbrk(0) - from) / 1024);
	return bad ? 2 : 0;
}
