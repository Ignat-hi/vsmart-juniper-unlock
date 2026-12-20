unsigned __int64 __fastcall sub_2A28(const char *a1, __int64 a2, unsigned __int64 a3)
{
  __int64 v6; // x19
  __int64 v7; // x24
  __int64 v8; // x23
  __int64 v9; // x8
  __int64 v10; // x9
  __int64 v11; // x8
  unsigned __int64 v12; // x24
  __int64 v13; // x22
  __int64 v14; // x20
  _QWORD v16[4]; // [xsp+0h] [xbp-C0h] BYREF
  unsigned int v17; // [xsp+2Ch] [xbp-94h] BYREF
  _BYTE v18[8]; // [xsp+30h] [xbp-90h] BYREF
  __int64 v19; // [xsp+38h] [xbp-88h]

  v6 = 0x8000000000000002uLL;
  sub_6D98(v18, 0, 96);
  v17 = 0;
  memset(v16, 0, sizeof(v16));
  if ( a1 == nullptr || a2 == 0 || a3 == 0 )
  {
    sub_5214(0x80000000LL, "write_partition: Invalid input!\n");
    return v6;
  }
  v16[3] = a1;
  memset(v16, 0, 24);
  v17 = 4;
  v7 = sub_4600(1542, v16, v18, &v17);
  if ( v7 < 0 )
  {
    sub_5214(0x80000000LL, "write_partition: Failed to get handle (label = %s)\n", a1);
    return v7;
  }
  if ( v17 >= 2 )
  {
    sub_5214(0x80000000LL, "write_partition: Ambiguity in Image partition\n");
    return v6;
  }
  if ( v17 == 0 )
  {
    sub_5214(0x80000000LL, "write_partition: Image partition not found\n");
    return 0x800000000000000EuLL;
  }
  v8 = v19;
  v9 = *(_QWORD *)(v19 + 8);
  v10 = *(_QWORD *)(v9 + 24);
  v11 = *(unsigned int *)(v9 + 12);
  v12 = (v10 + 1) * v11;
  if ( v12 < a3 )
  {
    sub_5214(0x80000000LL, "write_partition: buffer is too big!\n");
    return 0x8000000000000009uLL;
  }
  v13 = sub_6D84((v10 + 1) * v11);
  if ( v13 == 0 )
  {
    sub_5214(0x80000000LL, "write_partition: cannot allocated memory pool!\n");
    return 0x8000000000000009uLL;
  }
  v6 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD, unsigned __int64, __int64))(v8 + 24))(
         v8,
         **(unsigned int **)(v8 + 8),
         0,
         v12,
         v13);
  if ( v6 < 0 )
  {
    sub_5214(0x80000000LL, "write_partition: readblocks was unsuccessful\n");
  }
  else
  {
    sub_4BA8(v13, v12, a2, a3);
    v14 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD, unsigned __int64, __int64))(v8 + 32))(
            v8,
            **(unsigned int **)(v8 + 8),
            0,
            v12,
            v13);
    v6 = 0;
    if ( v14 < 0 )
    {
      sub_5214(0x80000000LL, "write_partition: writeblocks was unsuccessful\n");
      v6 = v14;
    }
  }
  sub_6D94(v13);
  return v6;
}
