void *__fastcall sub_69D4(unsigned int a1, unsigned __int64 a2, unsigned __int64 a3)
{
  __int64 v3; // x19
  unsigned __int64 v5; // x23
  _UNKNOWN **v6; // x8
  _UNKNOWN **v7; // x10
  _QWORD *v8; // x11
  unsigned __int64 v9; // x12
  void *v10; // x11
  void *result; // x0
  __int64 v12; // x3
  __int64 v13; // x21
  __int64 (__fastcall *v14)(__int64, __int64, __int64); // x9
  __int64 v15; // x0
  __int64 v16; // x21
  __int64 v17; // x12
  __int64 v18; // x15
  _QWORD v19[7]; // [xsp+0h] [xbp-70h] BYREF
  __int64 v20; // [xsp+38h] [xbp-38h] BYREF

  v3 = a2;
  if ( a2 == 0 )
    return nullptr;
  v5 = a3 - 1;
  v20 = 0xFFFFFFFFLL;
  if ( ((a3 - 1) & a3) != 0 )
  {
    sub_5318("UncachedMemoryAllocationLib.c", 104, "(Alignment & (Alignment - 1)) == 0");
    while ( 1 )
      ;
  }
  v6 = nullptr;
  v7 = &off_E1D0;
  while ( 1 )
  {
    v7 = (_UNKNOWN **)*v7;
    if ( v7 == &off_E1D0 )
      break;
    if ( *((_BYTE *)v7 - 4) == 0 )
    {
      v8 = v7 - 4;
      if ( *((_DWORD *)v7 - 2) == a1 && (*v8 & v5) == 0 )
      {
        v9 = (unsigned __int64)*(v7 - 2);
        if ( v9 == a2 )
        {
          result = (void *)*v8;
          *((_BYTE *)v7 - 4) = 1;
          v18 = qword_E320;
          *(v7 - 3) = result;
          qword_E320 = v18 - (a2 << 12);
          return result;
        }
        if ( v9 > a2 && (v6 == nullptr || (unsigned __int64)v6[2] > v9) )
          v6 = v7 - 4;
      }
    }
  }
  if ( v6 != nullptr )
  {
    v10 = v6[2];
    result = *v6;
    v12 = qword_E320;
    *((_BYTE *)v6 + 28) = 1;
    v6[1] = result;
    qword_E320 = v12 - ((_QWORD)v10 << 12);
    return result;
  }
  if ( a3 <= 0x1000 )
  {
    v5 = 0;
  }
  else if ( (a3 & 0xFFF) != 0 )
  {
    v3 = a2 + (a3 >> 12) + 1;
  }
  else
  {
    v3 = a2 + (a3 >> 12);
  }
  if ( (*((__int64 (__fastcall **)(__int64, _QWORD, __int64, __int64 *))off_E2D0 + 5))(1, a1, v3, &v20) < 0 )
  {
    v13 = (*((__int64 (__fastcall **)(_QWORD, _QWORD, __int64, __int64 *))off_E2D0 + 5))(0, a1, v3, &v20);
    if ( v13 < 0 )
    {
LABEL_31:
      sub_5214(0x80000000LL, "\nASSERT_EFI_ERROR (Status = %r)\n", v13);
      sub_5318("UncachedMemoryAllocationLib.c", 389, "!EFI_ERROR (Status)");
      return nullptr;
    }
  }
  v13 = (*((__int64 (__fastcall **)(__int64, _QWORD *))off_E300 + 7))(v20, v19);
  if ( v13 < 0
    || (v14 = *((__int64 (__fastcall **)(__int64, __int64, __int64))off_E300 + 8),
        qword_E318 = v19[3],
        (v13 = v14(v20, v3 << 12, 2)) < 0) )
  {
    (*((void (__fastcall **)(__int64, __int64))off_E2D0 + 6))(v20, v3);
    goto LABEL_31;
  }
  if ( sub_5E28(v20, v3 << 12) != 0 )
    sub_5214(0x80000000LL, "XN: 0x%016lx--0x%016lx [Failed]\n", v20, (_DWORD)v3 << 12);
  sub_8DA4(v20, v3 << 12);
  v15 = sub_3D70(48);
  v16 = v15;
  if ( v15 == 0 )
  {
    sub_5318("UncachedMemoryAllocationLib.c", 201, "((BOOLEAN)(0==1))");
    while ( 1 )
      ;
  }
  *(_QWORD *)v15 = v20;
  v17 = v20;
  *(_BYTE *)(v15 + 28) = 1;
  *(_DWORD *)(v15 + 24) = a1;
  *(_QWORD *)(v15 + 8) = (v17 + v5) & ~v5;
  *(_QWORD *)(v15 + 16) = v3;
  sub_91F4(&off_E1D0, v15 + 32);
  return *(void **)(v16 + 8);
}
