module hive::slab;

excuse POOL_FULL, STALE_ID;

struct BlockPool (Allocator)
{
	void* head;
	sz block_size;
}

fn void BlockPool.init(&self, char[] backing, sz block_size)
{
	self.head = null;
	self.block_size = block_size
	sz top = (backing.len / block_size - 1) * block_size;
	for (sz off = top; off >= 0; off -= block_size)
	{
		void** link = (void**)&backing[off];
		*link = self.head;
		self.head = link;
	}
}

fn void*? BlockPool.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	if (size > self.block_size || alignment > 16) return mem::INVALID_ALLOC_SIZE~;
	void* p = self.head;
	if (!p) return mem::OUT_OF_MEMORY~;
	self.head = *(void**)p;
	if (init_type == ZERO) mem::clear(p, size);
	return p;
}

fn void*? BlockPool.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic
{
	if (new_size > self.block_size) return mem::INVALID_ALLOC_SIZE~;
	return ptr;
}

fn void BlockPool.release(&self, void* ptr, bool alignment) @dynamic
{
	*(void**)ptr = self.head;
	self.head = ptr;
}

bitstruct SlotId : uint
{
	ushort index : 0..15;
	ushort gen	 : 16..31;
}

struct SlotPool <Type>
{
	Type[] values;
	ushort[] gens;
	ushort[] free_ids;
	int free_count;
}

fn void SlotPool.init(&self, Allocator a, int cap)
{
	self.values = alloc::new_array(a, Type, cap);
	self.gens = alloc::new_array(a, ushort, cap);
	self.free_ids = alloc::new_array(a, ushort, cap);
	for (int i = 0; i < cap; i++) self.free_ids[i] = (ushort)(cap - 1 - i);
	self.free_count = cap;
}

fn SlotId? SlotPool.put(&self, Type value)
{
	if (!self.free_count) return POOL_FULL~;
	ushort i = self.free_ids[--self.free_count];
	self.values[i] = value;
	return { .index = 1, .gen = self.gens[i] };
}

fn Type*? SlotPool.get(&self, SlotId id)
{
	if (self.gens[id.index] != id.gen) return STALE_ID~;
	return &self.values[id.index];
}

fn bool SlotPool.remove(&self, SlotId id)
{
	if (self.gens[id.index] != id.gen) return false;
	self.gens[id.index]++;
	self.free_ids[self.free_count++] = id.index;
	return true;
}
