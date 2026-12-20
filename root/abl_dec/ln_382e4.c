__int64 *__fastcall sub_382E4(__int64 a1)
{
  __int64 *v1; // x0
  __int64 v2; // x27
  __int64 v3; // x20
  __int64 *result; // x0
  unsigned __int16 v5; // w8
  int v6; // w9
  unsigned int v7; // w25
  _QWORD *v8; // x28
  unsigned __int64 v9; // x24
  unsigned int *v10; // x29
  __int64 v11; // x26
  unsigned __int8 *v12; // x8
  unsigned __int8 v13; // t1
  __int64 v14; // x0
  _QWORD *v15; // x1
  _QWORD *v16; // x2
  __int64 v17; // [xsp+8h] [xbp-78h]
  __int64 *v18; // [xsp+10h] [xbp-70h]
  unsigned int v19; // [xsp+1Ch] [xbp-64h]

  v1 = (__int64 *)sub_1370(a1);
  v2 = *v1;
  v3 = *v1 - 16;
  *v1 = v3;
  v17 = qword_571A8;
  v18 = v1;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  result = (__int64 *)sub_1E6E0();
  if ( byte_72415 != 0 )
    v5 = dword_5BE80;
  else
    v5 = 0;
  if ( byte_72415 != 0 )
    v6 = dword_5BE80 + 1;
  else
    v6 = (int)result;
  v19 = v6;
  while ( v19 > v5 )
  {
    v7 = v5;
    v8 = (_QWORD *)((char *)&unk_60728 + 3080 * v5);
    v9 = 0;
    v10 = (unsigned int *)(v8 + 384);
    while ( v9 < *v10 )
    {
      v11 = sub_3EB04(*v8, qword_55EF0, v3);
      result = (__int64 *)sub_286C4(v11);
      if ( v11 < 0 )
      {
        if ( (_BYTE)result != 0 )
        {
          result = (__int64 *)sub_3E6E8();
          if ( (_BYTE)result != 0 )
            result = (__int64 *)sub_2824C(
                                  0x400000,
                                  "Error getting the partition record for Lun %d and Handle: %d : %r\n",
                                  v7,
                                  (unsigned int)v9,
                                  v11);
        }
      }
      else if ( (_BYTE)result != 0 )
      {
        result = (__int64 *)sub_3E79C(result);
        if ( (_BYTE)result != 0 )
        {
          v12 = *(unsigned __int8 **)(v2 - 16);
          v13 = v12[40];
          v12 += 40;
          __setReg(18, (void *)v12[1]);
          result = (__int64 *)sub_2824C(
                                64,
                                "Name:[%s] StartLba: %u EndLba:%u\n",
                                v12 + 16,
                                (unsigned __int16)(*(v12 - 8) | (*(v12 - 7) << 8))
                              | ((unsigned __int16)(*(v12 - 6) | (*(v12 - 5) << 8)) << 16)
                              | ((unsigned __int64)((unsigned __int16)(*(v12 - 4) | (*(v12 - 3) << 8))
                                                  | ((unsigned __int16)(*(v12 - 2) | (*(v12 - 1) << 8)) << 16)) << 32),
                                (unsigned __int16)(v13 | ((unsigned __int8)KeGetPcr() << 8))
                              | ((unsigned __int16)(v12[2] | (v12[3] << 8)) << 16)
                              | ((unsigned __int64)((unsigned __int16)(v12[4] | (v12[5] << 8))
                                                  | ((unsigned __int16)(v12[6] | (v12[7] << 8)) << 16)) << 32));
        }
      }
      ++v9;
      v8 += 3;
    }
    v5 = v7 + 1;
  }
  if ( v17 == *(_QWORD *)(v2 - 8) )
  {
    *v18 = v2;
  }
  else
  {
    v14 = sub_D774(result);
    return sub_384F4(v14, v15, v16);
  }
  return result;
}
