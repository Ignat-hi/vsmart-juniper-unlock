__int64 __fastcall sub_40978(_BYTE *a1, unsigned __int64 a2, unsigned __int64 *a3, __int64 a4, unsigned __int64 a5)
{
  unsigned __int64 v5; // x10
  unsigned __int64 v6; // x9
  unsigned __int64 v7; // x8
  unsigned __int64 v9; // x11
  _BYTE *v10; // x8
  unsigned __int8 *v11; // x13
  unsigned __int64 v12; // x15
  unsigned __int64 v13; // x14
  unsigned __int64 v14; // x13
  unsigned __int64 v15; // x16
  __int64 v16; // x17
  __int64 v17; // x14
  unsigned __int64 v18; // x12
  unsigned __int64 v19; // x10
  unsigned __int64 v20; // x11
  char v21; // w14
  char v22; // w13

  if ( a5 == 0 )
  {
    *a3 = 0;
    return 0;
  }
  v5 = 3 * (a5 / 3);
  if ( a5 == v5 )
    v6 = a5 / 3;
  else
    v6 = a5 / 3 + 1;
  if ( v6 >> 62 != 0 )
  {
    v7 = -1;
LABEL_16:
    *a3 = v7;
    return 4294967254LL;
  }
  v7 = (4 * v6) | 1;
  if ( a1 == nullptr || v7 > a2 )
    goto LABEL_16;
  v9 = 0;
  v10 = a1;
  while ( v9 < v5 )
  {
    v11 = (unsigned __int8 *)(a4 + 2 + v9);
    v9 += 3LL;
    v12 = *(v11 - 1);
    v13 = *(v11 - 2);
    v14 = *v11;
    v15 = v13 >> 2;
    v16 = (v12 >> 4) | (16 * (v13 & 3));
    v17 = (v14 >> 6) | (4 * (v12 & 0xF));
    LOBYTE(v12) = aAbcdefghijklmn[v15];
    LOBYTE(v15) = aAbcdefghijklmn[v16];
    LOBYTE(v17) = aAbcdefghijklmn[v17];
    LOBYTE(v14) = aAbcdefghijklmn[v14 & 0x3F];
    *v10 = v12;
    v10[1] = v15;
    v10[2] = v17;
    v10[3] = v14;
    v10 += 4;
  }
  if ( v9 < a5 )
  {
    v18 = *(unsigned __int8 *)(a4 + v9);
    v19 = v9 + 1;
    if ( v9 + 1 >= a5 )
      v20 = 0;
    else
      v20 = *(unsigned __int8 *)(a4 + v9 + 1);
    v21 = aAbcdefghijklmn[(v20 >> 4) & 0xFFFFFFFFFFFFFCFLL | (16 * (v18 & 3))];
    v22 = 61;
    *v10 = aAbcdefghijklmn[v18 >> 2];
    v10[1] = v21;
    if ( v19 < a5 )
      v22 = aAbcdefghijklmn[(4 * (_BYTE)v20) & 0x3C];
    v10[2] = v22;
    v10[3] = 61;
    v10 += 4;
  }
  *a3 = v10 - a1;
  *v10 = 0;
  return 0;
}
